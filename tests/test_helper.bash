# Loaded by every test file: puts the fakes first on PATH and gives each test fresh logs.

setup() {
    REPO_ROOT="$(cd "$BATS_TEST_DIRNAME/.." && pwd)"
    PATH="$REPO_ROOT/tests/fakes:$PATH"
    AZ_LOG="$BATS_TEST_TMPDIR/az.log"
    CURL_LOG="$BATS_TEST_TMPDIR/curl.log"
    : >"$AZ_LOG"
    : >"$CURL_LOG"
    export PATH AZ_LOG CURL_LOG

    # fast retries in tests
    export SMOKE_ATTEMPTS=2 SMOKE_DELAY=0 HEALTH_TIMEOUT=0 POLL_INTERVAL=0

    export RESOURCE_GROUP=rg-test APP_NAME=shipyard-test
}

# Line number of the first az call containing the text, or nothing.
az_call_line() {
    grep -n -F -- "$1" "$AZ_LOG" | head -1 | cut -d: -f1
}

assert_called() {
    if ! grep -q -F -- "$1" "$AZ_LOG"; then
        echo "expected az call containing: $1" >&2
        echo "--- az calls ---" >&2
        cat "$AZ_LOG" >&2
        return 1
    fi
}

refute_called() {
    if grep -q -F -- "$1" "$AZ_LOG"; then
        echo "did not expect az call containing: $1" >&2
        echo "--- az calls ---" >&2
        cat "$AZ_LOG" >&2
        return 1
    fi
}
