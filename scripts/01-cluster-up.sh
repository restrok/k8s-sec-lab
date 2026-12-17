#!/usr/bin/env bash
set -euo pipefail

ROOT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
source "${ROOT_DIR}/versions.env"
export PATH="${ROOT_DIR}/.bin:${PATH}"
export KUBECONFIG="${ROOT_DIR}/.kubeconfig"

echo "[01-cluster-up] Checking host ports before creating kind cluster..."
for port in "${HOST_HTTP_PORT}" "${HOST_HTTPS_PORT}"; do
  if ss -tln 2>/dev/null | awk '{print $4}' | grep -qE ":${port}$"; then
    echo "ERROR: Port ${port} is already in use on host. Aborting to protect existing services."
    exit 1
  fi
done

if kind get clusters | grep -qx "${CLUSTER_NAME}"; then
  echo "[01-cluster-up] Cluster '${CLUSTER_NAME}' already exists. Refreshing isolated kubeconfig..."
  kind export kubeconfig --name "${CLUSTER_NAME}" --kubeconfig "${KUBECONFIG}"
else
  echo "[01-cluster-up] Creating kind cluster '${CLUSTER_NAME}' (disableDefaultCNI=true)..."
  kind create cluster \
    --name "${CLUSTER_NAME}" \
    --config "${ROOT_DIR}/kind-config.yaml" \
    --kubeconfig "${KUBECONFIG}"
fi

echo "[01-cluster-up] Note: Nodes will stay NotReady until Cilium CNI is installed in step 02."
kubectl get nodes
