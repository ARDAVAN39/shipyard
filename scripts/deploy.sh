#!/usr/bin/env bash
# Blue-green release of a new image to an Azure Container App that runs in multiple-revision mode.
#
#  1. Pin all traffic to the revision that serves users now (blue).
#  2. Create a revision with the new image (green). It gets no traffic.
#  3. Wait until green is healthy, then smoke-test it on its own revision URL.
#  4. Move all traffic to green and smoke-test the public URL.
#  5. Keep blue running for a quick rollback; deactivate anything older.
#
# Anything failing before step 4 leaves users on blue and deactivates green. A failure after the
# switch moves traffic back to blue. Either way the script exits non-zero.
#
# Required: RESOURCE_GROUP, APP_NAME, IMAGE, REVISION_SUFFIX, EXPECTED_COMMIT
# Optional: HEALTH_TIMEOUT (seconds, default 300), POLL_INTERVAL (seconds, default 10)
set -euo pipefail
script_dir="$(dirname "${BASH_SOURCE[0]}")"
# shellcheck source=scripts/lib.sh
source "$script_dir/lib.sh"

require_env RESOURCE_GROUP APP_NAME IMAGE REVISION_SUFFIX EXPECTED_COMMIT
health_timeout="${HEALTH_TIMEOUT:-300}"
poll_interval="${POLL_INTERVAL:-10}"
app=(--resource-group "$RESOURCE_GROUP" --name "$APP_NAME")
green="$APP_NAME--$REVISION_SUFFIX"

# --- 1. who serves traffic now ---
blue=$(az containerapp ingress traffic show "${app[@]}" \
    --query "[?weight > \`0\`] | [0].revisionName" --output tsv)
if [ -z "$blue" ] || [ "$blue" = "None" ]; then
    # traffic follows "latest revision" (e.g. right after the infrastructure was created)
    blue=$(az containerapp show "${app[@]}" --query properties.latestReadyRevisionName --output tsv)
fi
if [ -n "$blue" ] && [ "$blue" != "None" ]; then
    log "current revision: $blue; pinning all traffic to it"
    az containerapp ingress traffic set "${app[@]}" --revision-weight "$blue=100" --output none
else
    blue=""
    log "no revision serves traffic yet; this is the first release"
fi

abandon_green() {
    log "deactivating $green"
    az containerapp revision deactivate "${app[@]}" --revision "$green" --output none || true
    die "$1"
}

# --- 2. create green ---
log "creating revision $green with image $IMAGE"
az containerapp update "${app[@]}" --image "$IMAGE" --revision-suffix "$REVISION_SUFFIX" --output none

# --- 3. wait until healthy, then test it before any user sees it ---
log "waiting up to ${health_timeout}s for $green to become healthy"
waited=0
while true; do
    health=$(az containerapp revision show "${app[@]}" --revision "$green" \
        --query properties.healthState --output tsv)
    case "$health" in
        Healthy) break ;;
        Unhealthy) abandon_green "revision $green is unhealthy" ;;
    esac
    if [ "$waited" -ge "$health_timeout" ]; then
        abandon_green "revision $green was not healthy after ${health_timeout}s (last state: ${health:-none})"
    fi
    sleep "$poll_interval"
    waited=$((waited + poll_interval))
done

green_fqdn=$(az containerapp revision show "${app[@]}" --revision "$green" --query properties.fqdn --output tsv)
log "testing $green on its own URL before it receives traffic"
"$script_dir/smoke-test.sh" "https://$green_fqdn" "$EXPECTED_COMMIT" \
    || abandon_green "revision $green failed its smoke test; users stayed on ${blue:-nothing}"

# --- 4. switch ---
log "moving all traffic to $green"
az containerapp ingress traffic set "${app[@]}" --revision-weight "$green=100" --output none

app_fqdn=$(az containerapp show "${app[@]}" --query properties.configuration.ingress.fqdn --output tsv)
if ! "$script_dir/smoke-test.sh" "https://$app_fqdn" "$EXPECTED_COMMIT"; then
    if [ -n "$blue" ]; then
        log "public URL failed after the switch; moving traffic back to $blue"
        az containerapp ingress traffic set "${app[@]}" --revision-weight "$blue=100" --output none
    fi
    abandon_green "public smoke test failed after switching to $green"
fi

# --- 5. tidy up: keep green and blue, deactivate the rest ---
for revision in $(az containerapp revision list "${app[@]}" --query "[?properties.active].name" --output tsv); do
    if [ "$revision" != "$green" ] && [ "$revision" != "$blue" ]; then
        log "deactivating old revision $revision"
        az containerapp revision deactivate "${app[@]}" --revision "$revision" --output none
    fi
done

log "released $green (previous: ${blue:-none}) at https://$app_fqdn"
