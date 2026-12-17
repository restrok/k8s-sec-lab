#!/usr/bin/env bash
set -euo pipefail

ROOT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
source "${ROOT_DIR}/versions.env"
export PATH="${ROOT_DIR}/.bin:${PATH}"
export KUBECONFIG="${ROOT_DIR}/.kubeconfig"

echo "[04-argocd] Installing single-node lightweight ArgoCD ${ARGOCD_VERSION}..."
kubectl create namespace argocd --dry-run=client -o yaml | kubectl apply -f -

kubectl apply -n argocd --server-side --force-conflicts -f \
  "https://raw.githubusercontent.com/argoproj/argo-cd/${ARGOCD_VERSION}/manifests/install.yaml"

echo "[04-argocd] Tuning ArgoCD for low-RAM local lab (disabling dex & notifications, enabling insecure local HTTP)..."
kubectl -n argocd patch configmap argocd-cmd-params-cm \
  --type merge \
  -p '{"data":{"server.insecure":"true"}}'
kubectl -n argocd rollout restart deployment/argocd-server

# Scale down optional controllers not needed for local GitOps labs (~250MB+ RAM saved)
kubectl -n argocd scale deployment argocd-dex-server --replicas=0 || true
kubectl -n argocd scale deployment argocd-notifications-controller --replicas=0 || true

echo "[04-argocd] Waiting for core ArgoCD components..."
kubectl -n argocd wait --for=condition=Available deployment/argocd-server --timeout=240s
kubectl -n argocd wait --for=condition=Available deployment/argocd-repo-server --timeout=240s
kubectl -n argocd wait --for=condition=Available deployment/argocd-redis --timeout=240s
kubectl -n argocd rollout status statefulset/argocd-application-controller --timeout=240s
