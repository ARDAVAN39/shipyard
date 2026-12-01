#!/usr/bin/env bash
# Checks that a deployed instance is ready and runs the expected build.
#
#   scripts/smoke-test.sh https://shipyard-staging.example.azurecontainerapps.io 3f2a9c1
#
# Retries for a while, because a new revision can take some seconds to answer.
set -euo pipefail
# shellcheck source=scripts/lib.sh
source "$(dirname "${BASH_SOURCE[0]}")/lib.sh"

[ "$#" -eq 2 ] || die "usage: $0 <base-url> <expected-commit>"
base_url="${1%/}"
expected_commit="$2"
attempts="${SMOKE_ATTEMPTS:-12}"
delay="${SMOKE_DELAY:-5}"

for attempt in $(seq 1 "$attempts"); do
    if readiness=$(curl -fsS --max-time 10 "$base_url/actuator/health/readiness" 2>/dev/null) \
        && [ "$(jq -r .status <<<"$readiness")" = "UP" ] \
        && info=$(curl -fsS --max-time 10 "$base_url/api/info" 2>/dev/null); then
        commit=$(jq -r .commit <<<"$info")
        if [ "$commit" = "$expected_commit" ]; then
            log "smoke test passed: $base_url is ready and runs commit $commit"
            exit 0
        fi
        log "attempt $attempt/$attempts: $base_url runs commit $commit, expected $expected_commit"
    else
        log "attempt $attempt/$attempts: $base_url is not ready yet"
    fi
    if [ "$attempt" -lt "$attempts" ]; then
        sleep "$delay"
    fi
done

die "smoke test failed for $base_url"
