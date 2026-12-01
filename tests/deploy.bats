#!/usr/bin/env bats
# deploy.sh against a fake Azure CLI: checks which calls it makes, in which order, and what it
# does when something goes wrong.

load test_helper

setup_file() {
    export IMAGE=shipyardregistry.azurecr.io/shipyard-service:abc1234-42
    export REVISION_SUFFIX=b42-abc1234
    export EXPECTED_COMMIT=abc1234
}

GREEN=shipyard-test--b42-abc1234
BLUE=shipyard-test--b41-0ff1ce0

@test "releases a healthy revision and keeps the previous one for rollback" {
    export FAKE_TRAFFIC_REVISION=$BLUE
    export FAKE_ACTIVE_REVISIONS="shipyard-test--b40-0ld0000 $BLUE $GREEN"

    run "$REPO_ROOT/scripts/deploy.sh"

    [ "$status" -eq 0 ]
    assert_called "ingress traffic set --resource-group rg-test --name shipyard-test --revision-weight $BLUE=100"
    assert_called "containerapp update --resource-group rg-test --name shipyard-test --image $IMAGE --revision-suffix b42-abc1234"
    assert_called "ingress traffic set --resource-group rg-test --name shipyard-test --revision-weight $GREEN=100"
    assert_called "revision deactivate --resource-group rg-test --name shipyard-test --revision shipyard-test--b40-0ld0000"
    refute_called "--revision $BLUE --output none"
    refute_called "deactivate --resource-group rg-test --name shipyard-test --revision $GREEN"

    # blue is pinned before green exists, and green is tested before it gets traffic
    [ "$(az_call_line "revision-weight $BLUE=100")" -lt "$(az_call_line "containerapp update")" ]
    grep -q "curl https://$GREEN.example.test/api/info" "$CURL_LOG"
    grep -q "curl https://app.example.test/api/info" "$CURL_LOG"
    [[ "$output" == *"released $GREEN (previous: $BLUE)"* ]]
}

@test "an unhealthy revision never receives traffic" {
    export FAKE_TRAFFIC_REVISION=$BLUE
    export FAKE_HEALTH=Unhealthy

    run "$REPO_ROOT/scripts/deploy.sh"

    [ "$status" -ne 0 ]
    [[ "$output" == *"is unhealthy"* ]]
    refute_called "revision-weight $GREEN=100"
    assert_called "revision deactivate --resource-group rg-test --name shipyard-test --revision $GREEN"
}

@test "a revision that never becomes healthy is given up after the timeout" {
    export FAKE_TRAFFIC_REVISION=$BLUE
    export FAKE_HEALTH=None

    run "$REPO_ROOT/scripts/deploy.sh"

    [ "$status" -ne 0 ]
    [[ "$output" == *"was not healthy after"* ]]
    refute_called "revision-weight $GREEN=100"
}

@test "a revision serving the wrong build fails its smoke test before any user sees it" {
    export FAKE_TRAFFIC_REVISION=$BLUE
    export FAKE_SERVED_COMMIT=0ff1ce0

    run "$REPO_ROOT/scripts/deploy.sh"

    [ "$status" -ne 0 ]
    [[ "$output" == *"failed its smoke test; users stayed on $BLUE"* ]]
    refute_called "revision-weight $GREEN=100"
    assert_called "revision deactivate --resource-group rg-test --name shipyard-test --revision $GREEN"
}

@test "traffic goes back to the previous revision if the public URL fails after the switch" {
    export FAKE_TRAFFIC_REVISION=$BLUE
    export FAKE_CURL_FAIL=app.example.test

    run "$REPO_ROOT/scripts/deploy.sh"

    [ "$status" -ne 0 ]
    [[ "$output" == *"moving traffic back to $BLUE"* ]]
    [ "$(az_call_line "revision-weight $GREEN=100")" -lt "$(grep -n -F "revision-weight $BLUE=100" "$AZ_LOG" | tail -1 | cut -d: -f1)" ]
    assert_called "revision deactivate --resource-group rg-test --name shipyard-test --revision $GREEN"
}

@test "when traffic follows the latest revision, that revision is treated as the current one" {
    export FAKE_TRAFFIC_REVISION=None
    export FAKE_LATEST_READY=$BLUE

    run "$REPO_ROOT/scripts/deploy.sh"

    [ "$status" -eq 0 ]
    assert_called "revision-weight $BLUE=100"
}

@test "the first release works when nothing serves traffic yet" {
    export FAKE_TRAFFIC_REVISION=None
    export FAKE_LATEST_READY=None

    run "$REPO_ROOT/scripts/deploy.sh"

    [ "$status" -eq 0 ]
    [[ "$output" == *"this is the first release"* ]]
    assert_called "revision-weight $GREEN=100"
}

@test "refuses to start without its settings and names what is missing" {
    unset IMAGE EXPECTED_COMMIT

    run "$REPO_ROOT/scripts/deploy.sh"

    [ "$status" -ne 0 ]
    [[ "$output" == *"missing required environment variables: IMAGE EXPECTED_COMMIT"* ]]
    [ ! -s "$AZ_LOG" ]
}
