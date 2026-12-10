#!/usr/bin/env bash
set -euo pipefail

DATA_BRANCH="${DATA_BRANCH:-data}"
GITHUB_HOST="${GITHUB_HOST:-github.com}"
GIT_AUTHOR_NAME="${GIT_AUTHOR_NAME:-googletrans-test-bot}"
GIT_AUTHOR_EMAIL="${GIT_AUTHOR_EMAIL:-googletrans-test-bot@users.noreply.github.com}"
PUSH_TO_GIT="${PUSH_TO_GIT:-true}"
RUN_ON_STARTUP="${RUN_ON_STARTUP:-true}"
RUN_ONCE="${RUN_ONCE:-false}"
ALIGN_TO_HOUR="${ALIGN_TO_HOUR:-true}"
RUN_MINUTE_OFFSET="${RUN_MINUTE_OFFSET:-0}"
INTERVAL_SECONDS="${INTERVAL_SECONDS:-3600}"
SKIP_TESTS="${SKIP_TESTS:-false}"

export GITHUB_EVENT_NAME="${GITHUB_EVENT_NAME:-schedule}"
export GIT_ASKPASS="/usr/local/bin/git-askpass.sh"
export GIT_TERMINAL_PROMPT=0

SLEEP_PID=""

log() {
    printf '[%s] %s\n' "$(date -u '+%Y-%m-%dT%H:%M:%SZ')" "$*"
}

cleanup() {
    log "Received shutdown signal, exiting..."
    if [ -n "$SLEEP_PID" ]; then
        kill "$SLEEP_PID" 2>/dev/null || true
    fi
    exit 0
}

trap cleanup TERM INT

validate_git_config() {
    if [ -z "${GITHUB_REPOSITORY:-}" ]; then
        log "ERROR: GITHUB_REPOSITORY is required when PUSH_TO_GIT=true (e.g. owner/repo)."
        return 1
    fi
    if [ -z "${GITHUB_TOKEN:-}" ]; then
        log "ERROR: GITHUB_TOKEN is required when PUSH_TO_GIT=true."
        return 1
    fi
    return 0
}

fetch_existing_data() {
    local remote_url="https://${GITHUB_HOST}/${GITHUB_REPOSITORY}.git"
    local tmp_clone="/tmp/data-clone"

    rm -rf "$tmp_clone"
    mkdir -p /app/data

    log "Fetching existing telemetry from branch '${DATA_BRANCH}' of ${GITHUB_REPOSITORY}..."
    if git clone --depth 1 --branch "${DATA_BRANCH}" "$remote_url" "$tmp_clone" 2>/dev/null; then
        rm -rf "${tmp_clone}/.git"
        cp -f "${tmp_clone}/"* /app/data/ 2>/dev/null || true
        rm -rf "$tmp_clone"
        log "Existing telemetry loaded into /app/data."
    else
        rm -rf "$tmp_clone"
        log "No existing '${DATA_BRANCH}' branch found (or clone failed); starting with current /app/data."
    fi
}

push_data_branch() {
    local remote_url="https://${GITHUB_HOST}/${GITHUB_REPOSITORY}.git"
    local tmp_push="/tmp/data-push"

    rm -rf "$tmp_push"
    mkdir -p "$tmp_push"

    for f in history.csv latest_run.json heatmap_dark.svg heatmap_light.svg hourly_heatmap_dark.svg hourly_heatmap_light.svg; do
        if [ -f "/app/data/${f}" ]; then
            cp -f "/app/data/${f}" "${tmp_push}/${f}"
        fi
    done

    (
        cd "$tmp_push"
        git init -q -b "${DATA_BRANCH}"
        git config user.name "${GIT_AUTHOR_NAME}"
        git config user.email "${GIT_AUTHOR_EMAIL}"
        git add -A
        if git diff --cached --quiet; then
            log "No changes in telemetry files; skipping push."
        else
            git commit -q -m "chore: update test history and heatmaps"
            git push -q --force "$remote_url" "${DATA_BRANCH}"
            log "Force-pushed single-commit orphan '${DATA_BRANCH}' branch to ${GITHUB_REPOSITORY}."
        fi
    )
    rm -rf "$tmp_push"
}

run_cycle() {
    if [ "${PUSH_TO_GIT}" = "true" ]; then
        validate_git_config || return 1
        fetch_existing_data || return 1
    fi

    if [ "${SKIP_TESTS}" = "true" ]; then
        log "Running generate_report.py --skip-tests..."
        python3 /app/generate_report.py --skip-tests || return 1
    else
        log "Running googletrans test suite and generating report..."
        python3 /app/generate_report.py || return 1
    fi

    if [ "${PUSH_TO_GIT}" = "true" ]; then
        push_data_branch || return 1
    else
        log "PUSH_TO_GIT=${PUSH_TO_GIT}; skipping git push."
    fi
}

seconds_until_next_run() {
    python3 -c '
import os
from datetime import datetime, timezone, timedelta

align = os.environ.get("ALIGN_TO_HOUR", "true").lower() == "true"
if not align:
    print(max(1, int(os.environ.get("INTERVAL_SECONDS", "3600"))))
else:
    offset_min = max(0, min(59, int(os.environ.get("RUN_MINUTE_OFFSET", "0"))))
    now = datetime.now(timezone.utc)
    target = now.replace(minute=offset_min, second=0, microsecond=0)
    if target <= now:
        target += timedelta(hours=1)
    print(max(1, int((target - now).total_seconds())))
'
}

log "Starting googletrans-test runner (PUSH_TO_GIT=${PUSH_TO_GIT}, RUN_ONCE=${RUN_ONCE}, ALIGN_TO_HOUR=${ALIGN_TO_HOUR})."

if [ "${RUN_ONCE}" = "true" ]; then
    run_cycle
    exit $?
fi

if [ "${RUN_ON_STARTUP}" = "true" ]; then
    if ! run_cycle; then
        log "WARNING: Initial test/push cycle failed; will retry on next schedule."
    fi
fi

while true; do
    sleep_seconds="$(seconds_until_next_run)"
    log "Sleeping ${sleep_seconds}s until next scheduled run..."
    sleep "$sleep_seconds" &
    SLEEP_PID=$!
    wait "$SLEEP_PID" || true
    SLEEP_PID=""

    if ! run_cycle; then
        log "WARNING: Scheduled test/push cycle failed; will retry on next schedule."
    fi
done
