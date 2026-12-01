#!/usr/bin/env bats

load test_helper

@test "passes when the instance is ready and runs the expected commit" {
    export FAKE_SERVED_COMMIT=abc1234

    run "$REPO_ROOT/scripts/smoke-test.sh" https://staging.example.test/ abc1234

    [ "$status" -eq 0 ]
    grep -q "curl https://staging.example.test/actuator/health/readiness" "$CURL_LOG"
}

@test "fails when an old build answers" {
    export FAKE_SERVED_COMMIT=0ff1ce0

    run "$REPO_ROOT/scripts/smoke-test.sh" https://staging.example.test abc1234

    [ "$status" -ne 0 ]
    [[ "$output" == *"runs commit 0ff1ce0, expected abc1234"* ]]
}

@test "retries before giving up on an unreachable instance" {
    export FAKE_CURL_FAIL=staging.example.test

    run "$REPO_ROOT/scripts/smoke-test.sh" https://staging.example.test abc1234

    [ "$status" -ne 0 ]
    [ "$(grep -c readiness "$CURL_LOG")" -eq 2 ]
}

@test "needs a URL and a commit" {
    run "$REPO_ROOT/scripts/smoke-test.sh" https://staging.example.test

    [ "$status" -ne 0 ]
    [[ "$output" == *"usage:"* ]]
}
