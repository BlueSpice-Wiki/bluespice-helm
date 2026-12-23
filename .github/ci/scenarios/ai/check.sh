#!/bin/bash
# AI on: the wiki points to chat, ai sees the wiki export directory, and the
# chat bridge and ai answer over HTTP inside the cluster.
# Not checked: the chat UI port 3002. chat opens it only after the wiki answers
# /chatintegration/v1/ping, and the ChatIntegration extension is part of the
# pro edition only (CI runs the free images).
set -euo pipefail
NS=$1
host=$(kubectl -n "$NS" exec deploy/wiki-web -c wiki-web -- printenv CHAT_HOST || true)
if [ "$host" != chat ]; then
  echo "wiki-web has CHAT_HOST='$host', expected 'chat'" >&2
  exit 1
fi
kubectl -n "$NS" exec deploy/ai -c ai -- ls -ld /watch

# Run the HTTP checks in a pod and read its log afterwards: output of
# `kubectl run --attach` can get lost when the pod ends quickly.
kubectl -n "$NS" delete pod ai-http-check --ignore-not-found >/dev/null
kubectl -n "$NS" run ai-http-check \
  --image=curlimages/curl:8.11.1 \
  --restart=Never \
  --command -- /bin/sh -c '
    rc=0
    for url in http://chat:3000/ http://ai:8000/; do
      code=$(curl -s -o /dev/null -w "%{http_code}" --max-time 10 "$url")
      echo "$url -> HTTP $code"
      [ "$code" != "000" ] || rc=1
    done
    exit $rc
  ' >/dev/null
phase=""
for _ in $(seq 1 60); do
  phase=$(kubectl -n "$NS" get pod ai-http-check -o jsonpath='{.status.phase}')
  case "$phase" in Succeeded|Failed) break ;; esac
  sleep 2
done
kubectl -n "$NS" logs ai-http-check
kubectl -n "$NS" delete pod ai-http-check --ignore-not-found >/dev/null
if [ "$phase" != Succeeded ]; then
  echo "HTTP check failed (pod phase: ${phase:-unknown})" >&2
  exit 1
fi
