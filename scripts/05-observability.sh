#!/usr/bin/env bash
set -euo pipefail

ROOT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
source "${ROOT_DIR}/versions.env"
export PATH="${ROOT_DIR}/.bin:${PATH}"
export KUBECONFIG="${ROOT_DIR}/.kubeconfig"

echo "[05-observability] Adding Helm repositories..."
helm repo add prometheus-community https://prometheus-community.github.io/helm-charts >/dev/null 2>&1 || true
helm repo add grafana https://grafana.github.io/helm-charts >/dev/null 2>&1 || true
helm repo add grafana-community https://grafana-community.github.io/helm-charts >/dev/null 2>&1 || true
helm repo update prometheus-community grafana grafana-community >/dev/null

kubectl create namespace monitoring --dry-run=client -o yaml | kubectl apply -f -

echo "[05-observability] 1/4 Installing Prometheus (server-only, scraping Istio/Envoy)..."
helm upgrade --install prometheus prometheus-community/prometheus \
  --namespace monitoring \
  -f "${ROOT_DIR}/manifests/monitoring/prometheus-values.yaml" \
  --wait --timeout 5m

echo "[05-observability] 2/4 Installing Loki (SingleBinary/Monolithic, caches disabled)..."
LOKI_CHART="grafana/loki"
if ! helm show chart grafana/loki >/dev/null 2>&1; then
  LOKI_CHART="grafana-community/loki"
fi
helm upgrade --install loki "${LOKI_CHART}" \
  --namespace monitoring \
  -f "${ROOT_DIR}/manifests/monitoring/loki-values.yaml" \
  --wait --timeout 5m

echo "[05-observability] 3/4 Installing Grafana Alloy (DaemonSet log shipper)..."
helm upgrade --install alloy grafana/alloy \
  --namespace monitoring \
  -f "${ROOT_DIR}/manifests/monitoring/alloy-values.yaml" \
  --wait --timeout 5m

echo "[05-observability] 4/4 Provisioning Grafana dashboard + alerts + datasources..."
kubectl -n monitoring create configmap sec-lab-dashboard \
  --from-file=dashboard-traffic-waf.json="${ROOT_DIR}/manifests/monitoring/dashboard-traffic-waf.json" \
  --dry-run=client -o yaml | kubectl apply -f -

helm upgrade --install grafana grafana/grafana \
  --namespace monitoring \
  -f "${ROOT_DIR}/manifests/monitoring/grafana-values.yaml" \
  --wait --timeout 5m
