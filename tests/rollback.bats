#!/usr/bin/env bats

load test_helper

@test "moves traffic to the newest other active revision" {
    export FAKE_TRAFFIC_REVISION=shipyard-test--b42-abc1234
    export FAKE_ROLLBACK_CANDIDATE=shipyard-test--b41-0ff1ce0

    run "$REPO_ROOT/scripts/rollback.sh"

    [ "$status" -eq 0 ]
    assert_called "ingress traffic set --resource-group rg-test --name shipyard-test --revision-weight shipyard-test--b41-0ff1ce0=100"
    [[ "$output" == *"shipyard-test--b42-abc1234 is still running"* ]]
}

@test "uses the revision it is told to" {
    export FAKE_TRAFFIC_REVISION=shipyard-test--b42-abc1234
    export TARGET_REVISION=shipyard-test--b39-c0ffee0

    run "$REPO_ROOT/scripts/rollback.sh"

    [ "$status" -eq 0 ]
    assert_called "revision-weight shipyard-test--b39-c0ffee0=100"
    refute_called "sort_by"
}

@test "fails when there is nothing to roll back to" {
    export FAKE_TRAFFIC_REVISION=shipyard-test--b42-abc1234
    export FAKE_ROLLBACK_CANDIDATE=None

    run "$REPO_ROOT/scripts/rollback.sh"

    [ "$status" -ne 0 ]
    [[ "$output" == *"no other active revision"* ]]
    refute_called "ingress traffic set"
}

@test "refuses to roll back to the revision that already serves traffic" {
    export FAKE_TRAFFIC_REVISION=shipyard-test--b42-abc1234
    export TARGET_REVISION=shipyard-test--b42-abc1234

    run "$REPO_ROOT/scripts/rollback.sh"

    [ "$status" -ne 0 ]
    refute_called "ingress traffic set"
}
