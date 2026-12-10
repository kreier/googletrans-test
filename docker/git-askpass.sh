#!/bin/sh
case "$1" in
    Username*|username*)
        printf '%s\n' "x-access-token"
        ;;
    Password*|password*)
        printf '%s\n' "${GITHUB_TOKEN:-}"
        ;;
    *)
        printf '%s\n' ""
        ;;
esac
