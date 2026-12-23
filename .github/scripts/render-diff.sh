#!/bin/bash
# Renders the chart of BASE_DIR and HEAD_DIR with the same values and prints the
# difference, ignoring the chart version label.
# Exit code: 0 = identical, 1 = different, 2 = a chart failed to render.
set -uo pipefail
BASE_DIR=$1; HEAD_DIR=$2; shift 2
TMP=$(mktemp -d); trap 'rm -rf "$TMP"' EXIT
for side in base head; do
  dir=$BASE_DIR; [ "$side" = head ] && dir=$HEAD_DIR
  if ! helm template bluespice "$dir" -n bluespice "$@" > "$TMP/$side.raw"; then
    echo "helm template failed for $dir" >&2
    exit 2
  fi
  sed -E 's/(helm\.sh\/chart: bluespice-).*/\1VERSION/' "$TMP/$side.raw" > "$TMP/$side.yaml"
done
diff -u "$TMP/base.yaml" "$TMP/head.yaml"
