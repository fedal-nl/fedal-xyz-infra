KUBECTL ?= kubectl

INFRA_PATH := infrastructure/overlays/production
AICENTRALHUB_PATH := apps/aicentralhub/overlays/production
R2D2_PATH := apps/r2d2/overlays/production

.DEFAULT_GOAL := help

.PHONY: help validate-infra diff-infra deploy-infra status top deploy-aicentralhub status-aicentralhub backup-status-aicentralhub validate-r2d2 diff-r2d2 deploy-r2d2 status-r2d2 deploy-monitoring

help:
	@printf '%s\n' \
		'Usage: make <command>' \
		'' \
		'Infrastructure:' \
		'  validate-infra       Render production Kustomize manifests to validate them.' \
		'  diff-infra           Compare production infrastructure with the live cluster.' \
		'  deploy-infra         Apply production infrastructure to the live cluster.' \
		'' \
		'Applications:' \
		'  deploy-aicentralhub  Apply AI Central Hub and wait for its deployments.' \
		'  status-aicentralhub  List AI Central Hub pods, deployments, and services.' \
		'  backup-status-aicentralhub Show CloudNativePG scheduled and completed backups.' \
		'  deploy-r2d2          Apply R2D2 and wait for its deployment.' \
		'  status-r2d2          List R2D2 pods, deployments, and services.' \
		'' \
		'Monitoring:' \
		'  deploy-monitoring    Deploy the Prometheus and Grafana monitoring stack.' \
		'' \
		'Cluster status:' \
		'  status               List pods in all namespaces.' \
		'  top                  Show pod resource usage in all namespaces.' \
		'' \
		'Run make help to show this list.'

validate-infra:
	$(KUBECTL) kustomize $(INFRA_PATH)

diff-infra:
	$(KUBECTL) diff -k $(INFRA_PATH)

deploy-infra:
	$(KUBECTL) apply -k $(INFRA_PATH)

status:
	$(KUBECTL) get pods -A

top:
	$(KUBECTL) top pods -A

deploy-aicentralhub:
	$(KUBECTL) apply -k $(AICENTRALHUB_PATH)
	$(KUBECTL) rollout status deployment/aicentralhub-backend -n aicentralhub --timeout=180s
	$(KUBECTL) rollout status deployment/aicentralhub-celery -n aicentralhub --timeout=180s
	$(KUBECTL) rollout status deployment/aicentralhub-celery-beat -n aicentralhub --timeout=180s

status-aicentralhub:
	$(KUBECTL) get pods,deployments,services -n aicentralhub

backup-status-aicentralhub:
	@echo "Scheduled backups:"
	$(KUBECTL) get scheduledbackups.postgresql.cnpg.io -n aicentralhub
	@echo "\nBackup jobs:"
	$(KUBECTL) get backups.postgresql.cnpg.io -n aicentralhub
	@echo "\nPostgreSQL cluster:"
	$(KUBECTL) get clusters.postgresql.cnpg.io aicentralhub-postgres -n aicentralhub

validate-r2d2:
	$(KUBECTL) kustomize $(R2D2_PATH)

diff-r2d2:
	$(KUBECTL) diff -n r2d2 -k $(R2D2_PATH)

deploy-r2d2:
	$(KUBECTL) apply -k $(R2D2_PATH)
	$(KUBECTL) rollout status deployment/r2d2-api -n r2d2 --timeout=180s

status-r2d2:
	$(KUBECTL) get pods,deployments,services -n r2d2

deploy-monitoring:
	$(KUBECTL) apply --server-side -k infrastructure/monitoring/
	helm upgrade --install monitoring \
		prometheus-community/kube-prometheus-stack \
		--namespace monitoring \
		--create-namespace \
		--version 94.2.0 \
		-f infrastructure/monitoring/values.yaml \
		--wait \
		--timeout 10m