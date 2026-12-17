#!/usr/bin/env bash
set -euo pipefail

ROOT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
source "${ROOT_DIR}/versions.env"
export PATH="${ROOT_DIR}/.bin:${PATH}"
export KUBECONFIG="${ROOT_DIR}/.kubeconfig"

echo "[02-cilium] Installing Cilium ${CILIUM_VERSION} via Helm..."
# Crucial gotchas for kind + Istio sidecars:
# 1. socketLB.hostNamespaceOnly=true: Prevents Cilium eBPF socket-level LB from
#    bypassing Istio's iptables redirection inside pod network namespaces.
#    Without this, PeerAuthentication STRICT and AuthorizationPolicy can be bypassed!
# 2. operator.replicas=1: Keeps memory low on single-worker kind labs.
# 3. ipam.mode=kubernetes: Uses podCIDRs assigned by kind/kube-controller-manager.

helm repo add cilium https://helm.cilium.io/ >/dev/null 2>&1 || true
helm repo update cilium >/dev/null

helm upgrade --install cilium cilium/cilium \
  --version "${CILIUM_VERSION}" \
  --namespace kube-system \
  --set image.pullPolicy=IfNotPresent \
  --set ipam.mode=kubernetes \
  --set operator.replicas=1 \
  --set socketLB.hostNamespaceOnly=true \
  --set hubble.enabled=true \
  --set hubble.relay.enabled=false \
  --set hubble.ui.enabled=false \
  --wait \
  --timeout 5m

echo "[02-cilium] Waiting for nodes to become Ready..."
kubectl wait --for=condition=Ready nodes --all --timeout=180s
cilium status --wait
