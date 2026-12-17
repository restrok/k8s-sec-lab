#!/usr/bin/env bash
set -euo pipefail

ROOT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
source "${ROOT_DIR}/versions.env"
export PATH="${ROOT_DIR}/.bin:${PATH}"
export KUBECONFIG="${ROOT_DIR}/.kubeconfig"

echo "[03-istio-gateway] 1/2 Installing Kubernetes Gateway API CRDs (${GATEWAY_API_VERSION}) with --server-side..."
kubectl apply --server-side -f \
  "https://github.com/kubernetes-sigs/gateway-api/releases/download/${GATEWAY_API_VERSION}/standard-install.yaml"

echo "[03-istio-gateway] 2/2 Installing Istio ${ISTIO_VERSION} (minimal profile + JSON logs + DECODE_AND_MERGE_SLASHES)..."
istioctl install -y -f "${ROOT_DIR}/manifests/core/istio-operator.yaml"

echo "[03-istio-gateway] Waiting for istiod to be Ready..."
kubectl wait --for=condition=Available deployment/istiod -n istio-system --timeout=180s
istioctl version
