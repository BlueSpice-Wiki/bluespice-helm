#!/bin/bash
# AI on: the wiki points to chat, ai sees the wiki export directory, and
# chat bridge, chat UI and ai answer over HTTP inside the cluster.
set -euo pipefail
NS=$1
host=$(kubectl -n "$NS" exec deploy/wiki-web -c wiki-web -- printenv CHAT_HOST || true)
if [ "$host" != chat ]; then
  echo "wiki-web has CHAT_HOST='$host', expected 'chat'" >&2
  exit 1
fi
kubectl -n "$NS" exec deploy/ai -- ls -ld /watch
kubectl -n "$NS" delete pod ai-http-check --ignore-not-found >/dev/null
kubectl -n "$NS" run ai-http-check \
  --image=curlimages/curl:8.11.1 \
  --restart=Never --attach --rm \
  --command -- /bin/sh -c '
    for url in http://chat:3000/ http://chat:3002/ http://ai:8000/; do
      code=$(curl -s -o /dev/null -w "%{http_code}" --max-time 10 "$url")
      echo "$url -> HTTP $code"
      [ "$code" != "000" ] || exit 1
    done
  '
