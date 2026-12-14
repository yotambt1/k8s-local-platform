#!/usr/bin/env bash
# Chaos drills. Usage: scripts/chaos.sh kill-pod | drift | errors
set -euo pipefail
case "${1:-}" in
  kill-pod)
    pod=$(kubectl -n apps get pods -l app.kubernetes.io/name=podinfo -o name | shuf -n1)
    echo "Deleting $pod: the Deployment replaces it, the PDB keeps at least one serving"
    kubectl -n apps delete "$pod" --wait=false
    kubectl -n apps get pods -l app.kubernetes.io/name=podinfo -w --request-timeout=30s || true
    ;;
  drift)
    echo "Scaling podinfo by hand: ArgoCD selfHeal reverts it to what git says"
    kubectl -n apps patch hpa podinfo --type merge -p '{"spec":{"maxReplicas":1}}'
    echo "Watch it come back:  kubectl -n apps get hpa podinfo -w"
    ;;
  errors)
    echo "Sending requests to /status/500 for 3 minutes: PodinfoHighErrorRate fires after ~2 min"
    end=$((SECONDS + 180))
    while [ $SECONDS -lt $end ]; do
      curl -s -o /dev/null -H "Host: podinfo.localhost" http://localhost/status/500
      curl -s -o /dev/null -H "Host: podinfo.localhost" http://localhost/
    done
    ;;
  *) echo "usage: $0 kill-pod | drift | errors"; exit 1 ;;
esac
