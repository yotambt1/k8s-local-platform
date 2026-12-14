.PHONY: up down status wait test argocd-password load chaos-kill chaos-drift chaos-errors urls

up:               ## create the cluster and bootstrap GitOps (~5-8 min the first time)
	./bootstrap/up.sh
	./scripts/wait-for-apps.sh
	@$(MAKE) --no-print-directory urls

down:             ## delete the cluster
	./bootstrap/down.sh

status:           ## ArgoCD apps and pods
	kubectl -n argocd get applications.argoproj.io
	kubectl -n apps get pods,hpa

wait:
	./scripts/wait-for-apps.sh

test:             ## end-to-end smoke tests
	./scripts/smoke-test.sh

argocd-password:
	@kubectl -n argocd get secret argocd-initial-admin-secret -o jsonpath='{.data.password}' | base64 -d; echo

load:             ## k6 load test -> watch the HPA scale out
	kubectl -n apps delete job k6-load --ignore-not-found
	kubectl apply -f loadtest/k6-job.yaml
	@echo "watch: kubectl -n apps get hpa podinfo -w"

chaos-kill:       ## delete a pod -> self-healing
	./scripts/chaos.sh kill-pod
chaos-drift:      ## change the cluster by hand -> ArgoCD reverts it
	./scripts/chaos.sh drift
chaos-errors:     ## 5xx traffic -> alert fires
	./scripts/chaos.sh errors

urls:
	@echo "podinfo      http://podinfo.localhost"
	@echo "ArgoCD       http://argocd.localhost      (admin / make argocd-password)"
	@echo "Grafana      http://grafana.localhost     (admin / admin)"
	@echo "Prometheus   http://prometheus.localhost"
	@echo "Alertmanager http://alertmanager.localhost"
