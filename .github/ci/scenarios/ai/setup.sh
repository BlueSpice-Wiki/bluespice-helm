#!/bin/bash
# Creates the Neo4j password Secret that values.yaml refers to.
set -euo pipefail
NS=$1
kubectl -n "$NS" delete secret ci-ai-database --ignore-not-found
kubectl -n "$NS" create secret generic ci-ai-database \
  --from-literal=NEO4J_PASSWORD="$(openssl rand -hex 16)"
