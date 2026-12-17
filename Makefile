SHELL := /usr/bin/env bash
.SHELLFLAGS := -euo pipefail -c
include versions.env
export

export PATH := $(CURDIR)/.bin:$(PATH)
export KUBECONFIG := $(CURDIR)/.kubeconfig
BIND_ADDR ?= 0.0.0.0
HOST_IP := $(shell hostname -I 2>/dev/null | awk '{print $$1}')

.PHONY: help tools cluster cilium istio argocd observability demo up down status verify passwords pf-grafana pf-argocd pf-prometheus

help:
	@echo "k8s-sec-lab — Kubernetes Security & GitOps Learning Lab"
	@echo ""
	@echo "Setup & Lifecycle:"
	@echo "  make up            Install local CLI tools, create kind cluster, and deploy baseline stack"
	@echo "  make down          Delete ONLY the '$(CLUSTER_NAME)' kind cluster (leaves your other containers untouched)"
	@echo "  make status        Show nodes, pods, and RAM usage of '$(CLUSTER_NAME)' containers"
	@echo "  make verify        Run health checks (cluster, Cilium, Istio, Gateway, Loki logs)"
	@echo "  make passwords     Print Grafana and ArgoCD admin credentials"
	@echo ""
	@echo "Step-by-step targets (if you want to inspect each layer):"
	@echo "  make tools         Download pinned CLIs into ./.bin/"
	@echo "  make cluster       Create kind cluster ($(CLUSTER_NAME))"
	@echo "  make cilium        Install Cilium CNI (with hostNamespaceOnly socketLB for Istio)"
	@echo "  make istio         Install Gateway API CRDs + Istio (JSON access logs + DECODE_AND_MERGE_SLASHES)"
	@echo "  make argocd        Install single-node lightweight ArgoCD"
	@echo "  make observability Install Prometheus + Grafana + Loki (Monolithic) + Alloy"
	@echo "  make demo          Deploy demo-app (mesh) and non-mesh (legacy) baseline workloads"
	@echo ""
	@echo "Port-forwards (listening on $(BIND_ADDR)):"
	@echo "  make pf-grafana    http://$(HOST_IP):$(GRAFANA_LOCAL_PORT)"
	@echo "  make pf-argocd     http://$(HOST_IP):$(ARGOCD_LOCAL_PORT)"
	@echo "  make pf-prometheus http://$(HOST_IP):$(PROMETHEUS_LOCAL_PORT)"
	@echo ""
	@echo "Gateway HTTP endpoint (via kind NodePort mapping):"
	@echo "  http://$(HOST_IP):$(HOST_HTTP_PORT)"

tools:
	@./scripts/00-install-tools.sh

cluster:
	@./scripts/01-cluster-up.sh

cilium:
	@./scripts/02-cilium.sh

istio:
	@./scripts/03-istio-gateway.sh

argocd:
	@./scripts/04-argocd.sh

observability:
	@./scripts/05-observability.sh

demo:
	@./scripts/06-demo-workloads.sh

up: tools cluster cilium istio argocd observability demo verify

down:
	@if command -v kind >/dev/null 2>&1; then \
		kind delete cluster --name "$(CLUSTER_NAME)"; \
	else \
		echo "kind not found in $(CURDIR)/.bin or PATH"; \
	fi
	@rm -f "$(KUBECONFIG)"

status:
	@echo "=== Nodes ==="
	@kubectl get nodes -o wide
	@echo ""
	@echo "=== Pods ==="
	@kubectl get pods -A
	@echo ""
	@echo "=== Docker RAM for $(CLUSTER_NAME) ==="
	@docker stats --no-stream --format "table {{.Name}}\t{{.CPUPerc}}\t{{.MemUsage}}\t{{.MemPerc}}" \
		$$(docker ps -q --filter "name=$(CLUSTER_NAME)-") 2>/dev/null || true

verify:
	@./scripts/verify.sh

passwords:
	@echo "Grafana URL : http://$(HOST_IP):$(GRAFANA_LOCAL_PORT)"
	@echo "Grafana User: admin"
	@echo -n "Grafana Pass: "
	@kubectl -n monitoring get secret grafana -o jsonpath="{.data.admin-password}" 2>/dev/null | base64 -d || echo "<not ready>"
	@echo ""
	@echo "ArgoCD URL  : http://$(HOST_IP):$(ARGOCD_LOCAL_PORT)"
	@echo "ArgoCD User : admin"
	@echo -n "ArgoCD Pass : "
	@kubectl -n argocd get secret argocd-initial-admin-secret -o jsonpath="{.data.password}" 2>/dev/null | base64 -d || echo "<not ready>"
	@echo ""

pf-grafana:
	@echo "Forwarding Grafana to http://$(HOST_IP):$(GRAFANA_LOCAL_PORT) (Ctrl+C to stop)"
	@kubectl -n monitoring port-forward --address $(BIND_ADDR) svc/grafana $(GRAFANA_LOCAL_PORT):80

pf-argocd:
	@echo "Forwarding ArgoCD to http://$(HOST_IP):$(ARGOCD_LOCAL_PORT) (Ctrl+C to stop)"
	@kubectl -n argocd port-forward --address $(BIND_ADDR) svc/argocd-server $(ARGOCD_LOCAL_PORT):80

pf-prometheus:
	@echo "Forwarding Prometheus to http://$(HOST_IP):$(PROMETHEUS_LOCAL_PORT) (Ctrl+C to stop)"
	@kubectl -n monitoring port-forward --address $(BIND_ADDR) svc/prometheus-server $(PROMETHEUS_LOCAL_PORT):80
