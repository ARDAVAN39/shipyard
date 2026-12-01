#!/usr/bin/env bash
# Moves all traffic back to an earlier revision. deploy.sh keeps the previous revision running,
# so this takes seconds and needs no rebuild.
#
# Required: RESOURCE_GROUP, APP_NAME
# Optional: TARGET_REVISION (default: the newest active revision that is not serving traffic)
set -euo pipefail
# shellcheck source=scripts/lib.sh
source "$(dirname "${BASH_SOURCE[0]}")/lib.sh"

require_env RESOURCE_GROUP APP_NAME
app=(--resource-group "$RESOURCE_GROUP" --name "$APP_NAME")

current=$(az containerapp ingress traffic show "${app[@]}" \
    --query "[?weight > \`0\`] | [0].revisionName" --output tsv)
if [ -z "$current" ] || [ "$current" = "None" ]; then
    die "cannot tell which revision serves traffic now"
fi

target="${TARGET_REVISION:-}"
if [ -z "$target" ]; then
    target=$(az containerapp revision list "${app[@]}" \
        --query "sort_by([?properties.active && name != '$current'], &properties.createdTime)[-1].name" \
        --output tsv)
fi
if [ -z "$target" ] || [ "$target" = "None" ]; then
    die "no other active revision to roll back to"
fi
if [ "$target" = "$current" ]; then
    die "$target already serves all traffic"
fi

log "rolling back: moving all traffic from $current to $target"
az containerapp ingress traffic set "${app[@]}" --revision-weight "$target=100" --output none
log "rolled back to $target; $current is still running for investigation"
