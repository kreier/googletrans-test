# Docker Runner for `googletrans-test`

This Docker setup replicates the GitHub Actions hourly test runner on any Linux/macOS/Windows machine with Docker installed. On each hourly cycle it:

1. Fetches existing telemetry (`history.csv`, `latest_run.json`, SVGs) from the orphan `data` branch.
2. Runs `python3 generate_report.py` with `GITHUB_EVENT_NAME=schedule`.
3. Force-pushes the updated single-commit orphan `data` branch back to GitHub.

## Prerequisites

- Docker Engine & Docker Compose v2 (`docker compose`)
- A GitHub Personal Access Token (PAT) with write access to the repository's contents:
  - **Fine-grained PAT (recommended):** Repository access -> `kreier/googletrans-test` (or your fork), Permissions -> **Contents: Read and write**.
  - **Classic PAT:** `repo` (or `public_repo` for public repositories).

## Quick Start (Prebuilt Image from GHCR)

Once the `Publish Docker Image` GitHub Actions workflow has run, you can pull and run the prebuilt multi-arch (`linux/amd64`, `linux/arm64`) image on any machine without building locally:

```bash
docker pull ghcr.io/kreier/googletrans-test:latest

docker run -d \
  --name googletrans-test-runner \
  --restart unless-stopped \
  -e GITHUB_REPOSITORY=kreier/googletrans-test \
  -e GITHUB_TOKEN=github_pat_... \
  ghcr.io/kreier/googletrans-test:latest
```

## Quick Start (Docker Compose)

1. Copy the example environment file and add your repository and token:
   ```bash
   cp .env.example .env
   ```
   Edit `.env`:
   ```env
   GITHUB_REPOSITORY=kreier/googletrans-test
   GITHUB_TOKEN=github_pat_...
   ```

2. Pull the prebuilt image (or build locally with `--build`) and start the container:
   ```bash
   docker compose pull && docker compose up -d
   ```

3. Check logs:
   ```bash
   docker compose logs -f
   ```

## Running Without Docker Compose

```bash
docker build -t googletrans-test-runner .

docker run -d \
  --name googletrans-test-runner \
  --restart unless-stopped \
  -e GITHUB_REPOSITORY=kreier/googletrans-test \
  -e GITHUB_TOKEN=github_pat_... \
  googletrans-test-runner
```

## One-Shot Mode (for Host `cron` / `systemd` / Kubernetes `CronJob`)

Set `RUN_ONCE=true` to execute one test-and-push cycle and exit:

```bash
docker run --rm \
  -e RUN_ONCE=true \
  -e GITHUB_REPOSITORY=kreier/googletrans-test \
  -e GITHUB_TOKEN=github_pat_... \
  googletrans-test-runner
```

## Local Dry-Run (No Git Push)

To test locally without pushing to GitHub, set `PUSH_TO_GIT=false` (and optionally `SKIP_TESTS=true` to skip network calls to Google Translate):

```bash
docker run --rm \
  -e PUSH_TO_GIT=false \
  -e RUN_ONCE=true \
  -v "$(pwd)/data:/app/data" \
  -v "$(pwd)/public:/app/public" \
  googletrans-test-runner
```

## Environment Variables

| Variable | Default | Description |
| --- | --- | --- |
| `GITHUB_REPOSITORY` | *(required if pushing)* | Target `owner/repo` |
| `GITHUB_TOKEN` | *(required if pushing)* | GitHub PAT with `Contents: Read and write` |
| `GITHUB_HOST` | `github.com` | Git host domain |
| `DATA_BRANCH` | `data` | Orphan branch name for telemetry |
| `GIT_AUTHOR_NAME` | `googletrans-test-bot` | Git commit author name |
| `GIT_AUTHOR_EMAIL` | `googletrans-test-bot@users.noreply.github.com` | Git commit author email |
| `PUSH_TO_GIT` | `true` | Clone & force-push `DATA_BRANCH` |
| `RUN_ON_STARTUP` | `true` | Run a cycle immediately on container start |
| `RUN_ONCE` | `false` | Run one cycle and exit |
| `ALIGN_TO_HOUR` | `true` | Align runs to UTC hour + `RUN_MINUTE_OFFSET` |
| `RUN_MINUTE_OFFSET` | `0` | Minute past each UTC hour (`0`–`59`) when `ALIGN_TO_HOUR=true` |
| `INTERVAL_SECONDS` | `3600` | Sleep interval when `ALIGN_TO_HOUR=false` |
| `SKIP_TESTS` | `false` | Pass `--skip-tests` to `generate_report.py` |
| `GITHUB_EVENT_NAME` | `schedule` | Sets trigger label (`scheduled` when `schedule`) |
