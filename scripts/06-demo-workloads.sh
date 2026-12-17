#!/usr/bin/env bash
set -euo pipefail

ROOT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
export PATH="${ROOT_DIR}/.bin:${PATH}"
export KUBECONFIG="${ROOT_DIR}/.kubeconfig"

echo "[06-demo-workloads] Deploying baseline demo-app (mesh) and non-mesh (legacy-client)..."
kubectl apply -f "${ROOT_DIR}/manifests/demo/workloads.yaml"

echo "[06-demo-workloads] Waiting for demo pods to become Ready..."
kubectl -n demo-app wait --for=condition=Available deployment/backend deployment/frontend --timeout=180s
kubectl -n non-mesh wait --for=condition=Available deployment/legacy-client --timeout=180s

echo "[06-demo-workloads] Pod summary (note 2/2 in demo-app vs 1/1 in non-mesh):"
kubectl get pods -n demo-app -o wide
kubectl get pods -n non-mesh -o wide
