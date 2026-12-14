# k8s-local-platform

[![CI](https://github.com/yotambt1/k8s-local-platform/actions/workflows/ci.yml/badge.svg)](https://github.com/yotambt1/k8s-local-platform/actions/workflows/ci.yml) ![License: MIT](https://img.shields.io/badge/license-MIT-blue)

A complete Kubernetes platform on your laptop in one command: a multi-node cluster, GitOps with ArgoCD, ingress, monitoring and alerting, autoscaling, namespace guardrails and a demo workload. You can break it on purpose and watch it heal.

**CI builds the whole cluster on every push to main** and runs end-to-end tests against it, so the badge above means the platform actually comes up, not just that the YAML is valid.

```mermaid
flowchart LR
  subgraph kind["kind cluster (1 control plane + 2 workers)"]
    ARGO[ArgoCD] -->|syncs from git| APPS
    subgraph APPS[" "]
      T[Traefik ingress]
      M[kube-prometheus-stack<br/>Prometheus · Alertmanager · Grafana]
      MS[metrics-server]
      P[platform<br/>quotas · limits · netpols · PDB<br/>alerts · dashboard]
      W[podinfo + HPA]
    end
  end
  GIT[(this repo<br/>gitops/)] --> ARGO
  YOU[localhost:80] --> T --> W
  M -.->|scrapes| W
```

## Run it

Requirements: Docker, [kind](https://kind.sigs.k8s.io/), kubectl, helm (on a Mac: `brew install kind kubectl helm`). About 4 GB of free RAM.

```bash
make up      # cluster + ArgoCD, then everything else syncs from git (~5–8 min the first time)
make test    # end-to-end smoke tests
make down    # delete it all
```

| | URL | Login |
|---|---|---|
| podinfo | http://podinfo.localhost | |
| ArgoCD | http://argocd.localhost | `admin` / `make argocd-password` |
| Grafana | http://grafana.localhost | `admin` / `admin` |
| Prometheus | http://prometheus.localhost | |
| Alertmanager | http://alertmanager.localhost | |

## How it's built

**Only ArgoCD is installed by hand** (`bootstrap/up.sh`). It gets one *root* Application pointing at `gitops/apps/`, and from there every component is a git-managed Application, installed in order with sync waves:

| Wave | App | What it does |
|---|---|---|
| -2 | metrics-server | CPU and memory metrics for the HPA |
| -1 | monitoring | kube-prometheus-stack; ServiceMonitors and rules are picked up from every namespace |
| 0 | traefik | Ingress controller on NodePorts that kind maps to `localhost:80/443` |
| 1 | platform | Namespace guardrails (LimitRange, ResourceQuota), default-deny NetworkPolicies, a PDB, PrometheusRules and a Grafana dashboard. Plain YAML from this repo. |
| 2 | podinfo | Demo service with an HPA (2→6 replicas at 60% CPU), a ServiceMonitor and an Ingress |

Apps retry with backoff, because CRDs from one app (for example ServiceMonitor) may not exist yet when another syncs. Self-heal is on, so changes made with `kubectl` are reverted to what git says.

> ingress-nginx was retired in 2026, so the platform uses Traefik.

## Break it

| Drill | Command | What you should see |
|---|---|---|
| Pod failure | `make chaos-kill` | The pod is replaced; the PDB keeps at least one serving |
| Config drift | `make chaos-drift` | You change the HPA by hand; ArgoCD reverts it within a minute |
| Error spike | `make chaos-errors` | `PodinfoHighErrorRate` fires in Prometheus/Alertmanager after ~2 min |
| Load | `make load` | A k6 job (60 virtual users) drives CPU up; the HPA scales podinfo out; watch it in Grafana |

Each alert has a runbook: [`docs/runbooks.md`](docs/runbooks.md).

## CI

- **lint** (every PR): `shellcheck`, and kubeconform against the Kubernetes, ArgoCD and Prometheus CRD schemas
- **e2e** (main): creates the kind cluster on the GitHub runner, bootstraps ArgoCD, waits until all apps are *Synced* and *Healthy*, then checks:
  1. podinfo answers through Traefik
  2. Prometheus scrapes it
  3. the alert rules are loaded
  4. the HPA gets CPU metrics
  5. the Grafana dashboard exists

  On failure it prints pods, apps and events.

## Layout
```
kind/cluster.yaml        3-node cluster, port mappings
bootstrap/               ArgoCD install + root app (the only imperative step)
gitops/apps/             one ArgoCD Application per component (sync waves)
gitops/platform/         guardrails, network policies, alerts, dashboard
scripts/                 wait-for-apps, smoke tests, chaos drills
loadtest/                k6 job
docs/runbooks.md
```

## Limits and next steps
- The admin passwords are fine for a laptop. A real setup would use External Secrets or Sealed Secrets.
- No TLS locally; cert-manager with a local CA would add it.
- ArgoCD watches `main`, so the full e2e test runs after merge. Pointing the root app at the PR's commit would test PRs end to end too.
