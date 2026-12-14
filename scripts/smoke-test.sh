#!/usr/bin/env bash
# End-to-end checks: traffic goes through the ingress, metrics reach Prometheus, HPA has metrics.
set -euo pipefail
fail() { echo "FAIL: $*"; exit 1; }
retry() { for _ in $(seq 1 30); do "$@" && return 0; sleep 5; done; return 1; }

echo "1) podinfo answers through Traefik on localhost:80"
retry curl -sf -H "Host: podinfo.localhost" http://localhost/ -o /tmp/podinfo.json || fail "no response from podinfo via ingress"
grep -q '"hostname"' /tmp/podinfo.json || fail "unexpected podinfo response"
echo "   ok: $(grep -o '"version": *"[^"]*"' /tmp/podinfo.json)"

echo "2) Prometheus is scraping podinfo"
for _ in $(seq 1 20); do curl -s -H "Host: podinfo.localhost" http://localhost/ >/dev/null; done
check_target() {
  curl -sf -H "Host: prometheus.localhost" \
    "http://localhost/api/v1/query?query=up%7Bnamespace%3D%22apps%22%7D" | grep -q '"value":\[[^]]*,"1"\]'
}
retry check_target || fail "podinfo target is not up in Prometheus"
echo "   ok"

echo "3) Alert rules are loaded"
retry sh -c 'curl -sf -H "Host: prometheus.localhost" http://localhost/api/v1/rules | grep -q PodinfoHighErrorRate' \
  || fail "PrometheusRule not loaded"
echo "   ok"

echo "4) HPA reads CPU metrics (metrics-server works)"
retry sh -c 'kubectl -n apps get hpa podinfo -o jsonpath="{.status.currentMetrics[0].resource.current.averageUtilization}" | grep -qE "^[0-9]+$"' \
  || fail "HPA has no CPU metrics"
echo "   ok"

echo "5) Grafana is up and has the dashboard"
retry sh -c 'curl -sf -u admin:admin -H "Host: grafana.localhost" "http://localhost/api/search?query=podinfo" | grep -q "Platform"' \
  || fail "dashboard not found in Grafana"
echo "   ok"

echo "All smoke tests passed."
