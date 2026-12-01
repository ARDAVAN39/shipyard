#!/usr/bin/env bash
# Shared helpers for the deployment scripts. Source it; do not run it.

log() {
    printf '[%s] %s\n' "$(date -u +%H:%M:%S)" "$*" >&2
}

die() {
    log "ERROR: $*"
    exit 1
}

# Fails with one message listing every required variable that is missing or empty.
require_env() {
    local missing=()
    local name
    for name in "$@"; do
        if [ -z "${!name:-}" ]; then
            missing+=("$name")
        fi
    done
    if [ "${#missing[@]}" -gt 0 ]; then
        die "missing required environment variables: ${missing[*]}"
    fi
}
