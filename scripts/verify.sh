#!/usr/bin/env bash
set -euo pipefail

ROOT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
source "${ROOT_DIR}/versions.env"
export PATH="${ROOT_DIR}/.bin:${PATH}"
export KUBECONFIG="${ROOT_DIR}/.kubeconfig"

echo "=== [verify] 1. Cluster & Nodes ==="
kubectl get nodes

echo ""
echo "=== [verify] 2. Cilium Status ==="
cilium status

echo ""
echo "=== [verify] 3. Gateway API CRDs & Istio ==="
kubectl get crd gateways.gateway.networking.k8s.io httproutes.gateway.networking.k8s.io
kubectl -n istio-system get pods

echo ""
echo "=== [verify] 4. Demo Workloads & Baseline Traffic ==="
kubectl -n demo-app get pods
kubectl -n non-mesh get pods
kubectl -n non-mesh exec deploy/legacy-client -- curl -fsS -m 5 http://backend.demo-app.svc.cluster.local/
echo ""
kubectl -n demo-app exec deploy/frontend -c frontend -- wget -qO- -T 5 http://backend.demo-app.svc.cluster.local/
echo ""

echo ""
echo "=== [verify] 5. Loki Receiving Envoy JSON Logs ==="
# Give Alloy a few seconds to ship the baseline request logs generated above
sleep 4
kubectl -n monitoring exec deploy/grafana -- \
  wget -qO- 'http://loki.monitoring.svc.cluster.local:3100/loki/api/v1/query_range?query=%7Bcontainer%3D%22istio-proxy%22%7D&limit=5' \
  | head -c 500 || echo "Loki query pending (logs may take ~10s on first boot)"
echo ""

echo ""
echo "=== [verify] 6. Access Info & Credentials ==="
HOST_IP="$(hostname -I 2>/dev/null | awk '{print $1}')"
HOST_IP="${HOST_IP:-127.0.0.1}"
echo "Grafana   : make pf-grafana   -> http://${HOST_IP}:${GRAFANA_LOCAL_PORT}"
echo "ArgoCD    : make pf-argocd    -> http://${HOST_IP}:${ARGOCD_LOCAL_PORT}"
echo "Prometheus: make pf-prometheus-> http://${HOST_IP}:${PROMETHEUS_LOCAL_PORT}"
echo "Gateway   : (configured in Exercise 04) -> http://${HOST_IP}:${HOST_HTTP_PORT}"
echo "Run 'make passwords' to print admin credentials."
