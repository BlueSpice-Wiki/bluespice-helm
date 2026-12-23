#!/bin/bash
# Checks from inside the cluster that the wiki Service serves a BlueSpice page.
set -euo pipefail
NS=${1:-bluespice}
kubectl -n "$NS" delete pod wiki-http-check --ignore-not-found >/dev/null
kubectl -n "$NS" run wiki-http-check \
  --image=curlimages/curl:8.11.1 \
  --restart=Never --attach --rm \
  --command -- /bin/sh -c '
    for i in $(seq 1 120); do
      if curl -fsSL -o /tmp/wiki.html http://wiki-web/ \
         && grep -qi bluespice /tmp/wiki.html; then
        echo "BlueSpice served a wiki page over HTTP."
        exit 0
      fi
      echo "Attempt ${i}/120: wiki not ready yet, retrying in 5s..."
      sleep 5
    done
    echo "Wiki did not serve a BlueSpice page in time." >&2
    exit 1
  '
