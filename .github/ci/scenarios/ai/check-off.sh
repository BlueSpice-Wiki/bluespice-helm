#!/bin/bash
# AI off again: the AI Deployments are gone, the Neo4j volume is kept.
set -euo pipefail
NS=$1
for d in chat ai ai-database; do
  if kubectl -n "$NS" get deployment "$d" >/dev/null 2>&1; then
    echo "Deployment $d still exists after turning AI off" >&2
    exit 1
  fi
done
kubectl -n "$NS" get pvc ai-database-pvc
