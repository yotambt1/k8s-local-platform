#!/usr/bin/env bash
# Creates the kind cluster, installs ArgoCD, and hands everything else to GitOps.
set -euo pipefail
cd "$(dirname "$0")/.."

ARGOCD_CHART_VERSION="10.20.12"
CLUSTER=platform

need() { command -v "$1" >/dev/null || { echo "missing: $1 ($2)"; exit 1; }; }
need docker  "https://docs.docker.com/get-docker/"
need kind    "brew install kind"
need kubectl "brew install kubectl"
need helm    "brew install helm"

if ! kind get clusters | grep -qx "$CLUSTER"; then
  kind create cluster --config kind/cluster.yaml --wait 120s
else
  echo "cluster '$CLUSTER' already exists"
fi
kubectl config use-context "kind-$CLUSTER" >/dev/null

echo "==> ArgoCD"
helm repo add argo https://argoproj.github.io/argo-helm >/dev/null 2>&1 || true
helm repo update argo >/dev/null
helm upgrade --install argocd argo/argo-cd --version "$ARGOCD_CHART_VERSION" \
  -n argocd --create-namespace -f bootstrap/argocd-values.yaml --wait --timeout 5m

echo "==> root app (everything else comes from git)"
kubectl apply -f bootstrap/root-app.yaml

echo
echo "ArgoCD is syncing the platform. Watch it with:  make status"
echo "ArgoCD admin password:  make argocd-password"
