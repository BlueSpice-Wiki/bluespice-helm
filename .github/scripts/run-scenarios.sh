#!/bin/bash
# Runs every scenario in .github/ci/scenarios/ against the installed release:
# turn the feature on in the existing installation, check it, turn it off
# again, check again. A scenario is a folder with
#   values.yaml   values that turn the feature on (required)
#   setup.sh      run before turning it on, e.g. to create a Secret (optional)
#   check.sh      checks while it is on (optional)
#   check-off.sh  checks after it is off again (optional)
# The scripts get the namespace as first argument. Every step also checks
# that the wiki still serves a page.
set -euo pipefail
CHART=${CHART:-./charts/bluespice}
RELEASE=${RELEASE:-bluespice}
NS=${NS:-bluespice}
HERE=$(cd "$(dirname "$0")" && pwd)
SCENARIOS=${SCENARIOS:-$HERE/../ci/scenarios}
TMP=$(mktemp -d); trap 'rm -rf "$TMP"' EXIT

# the values of the installation before any scenario, to return to after each
helm get values "$RELEASE" -n "$NS" -o yaml > "$TMP/before.yaml"

settle() {
  kubectl -n "$NS" wait --for=condition=Available deployment --all --timeout=900s
  # no pod of the previous version may still answer the checks
  for d in $(kubectl -n "$NS" get deployment -o name); do
    kubectl -n "$NS" rollout status "$d" --timeout=600s
  done
  "$HERE/check-wiki.sh" "$NS"
}

for dir in "$SCENARIOS"/*/; do
  dir=${dir%/}
  name=$(basename "$dir")

  echo "::group::Scenario $name: on"
  if [ -f "$dir/setup.sh" ]; then bash "$dir/setup.sh" "$NS"; fi
  helm upgrade "$RELEASE" "$CHART" -n "$NS" --reset-then-reuse-values \
    -f "$dir/values.yaml" --wait --timeout 15m
  settle
  if [ -f "$dir/check.sh" ]; then bash "$dir/check.sh" "$NS"; fi
  echo "::endgroup::"

  echo "::group::Scenario $name: off"
  helm upgrade "$RELEASE" "$CHART" -n "$NS" --reset-values \
    -f "$TMP/before.yaml" --wait --timeout 15m
  settle
  if [ -f "$dir/check-off.sh" ]; then bash "$dir/check-off.sh" "$NS"; fi
  echo "::endgroup::"
done
