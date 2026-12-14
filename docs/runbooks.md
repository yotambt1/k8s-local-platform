# Runbooks

## PodinfoHighErrorRate
More than 5% of requests return 5xx.
- **Check:** Grafana "Platform – podinfo", panel *Requests by status*. Did it start right after a sync? Look at `argocd app history podinfo` or the last commit to `gitops/`.
- **Check:** `kubectl -n apps logs -l app.kubernetes.io/name=podinfo --since=10m`
- **Fix:** if a change in git caused it, revert the commit. ArgoCD rolls back on its own. Don't fix it with `kubectl edit`, because selfHeal will undo it.
- Drill: `make chaos-errors`

## PodinfoHighLatencyP95
- **Check:** CPU per pod panel. Are pods at their CPU limit? `kubectl -n apps get hpa podinfo`
- **Fix:** if the HPA is already at max, see the next runbook. Otherwise check whether something else is slow.

## PodinfoAtMaxReplicas
The HPA can't add pods, so load beyond this point turns into latency and errors.
- **Check:** is the traffic real, or a test (`kubectl -n apps get jobs`)?
- **Check:** does the namespace quota still have room? `kubectl -n apps describe resourcequota`
- **Fix:** raise `hpa.maxReplicas` in `gitops/apps/04-podinfo.yaml`, commit and push. Raise the quota in `gitops/platform/guardrails.yaml` too if it's the limit.
- Drill: `make load`

## PodCrashLooping
- **Check:** `kubectl -n apps logs <pod> --previous` and `kubectl -n apps describe pod <pod>` (OOMKilled? probe failures?)
- **Fix:** OOMKilled means raising the memory limit in git. A bad version means reverting the commit.
