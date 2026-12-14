#!/usr/bin/env bash
# Waits until every ArgoCD Application is Synced + Healthy (or times out).
set -euo pipefail
TIMEOUT=${1:-900}
end=$((SECONDS + TIMEOUT))
expected="metrics-server monitoring traefik platform podinfo root"
while true; do
  table=$(kubectl -n argocd get applications.argoproj.io \
    -o custom-columns=NAME:.metadata.name,SYNC:.status.sync.status,HEALTH:.status.health.status --no-headers 2>/dev/null || true)
  ok=0; total=0
  for app in $expected; do
    total=$((total + 1))
    if echo "$table" | grep -E "^${app}[[:space:]]+Synced[[:space:]]+Healthy" >/dev/null; then ok=$((ok + 1)); fi
  done
  pending=$(echo "$table" | awk '$2!="Synced" || $3!="Healthy" {printf "%s(%s/%s) ", $1, $2, $3}')
  echo "[$(date +%H:%M:%S)] $ok/$total synced+healthy  ${pending:+waiting on: $pending}"
  [ "$ok" -eq "$total" ] && { echo "$table"; exit 0; }
  if [ $SECONDS -ge $end ]; then
    echo "timed out. Current state:"; echo "$table"
    kubectl -n argocd get applications.argoproj.io -o yaml | grep -A5 "conditions:" || true
    exit 1
  fi
  sleep 15
done
