#!/usr/bin/env bash
set -euo pipefail

# Installs pinned lab CLIs into ./.bin/ so nothing global on your host is modified.
ROOT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
source "${ROOT_DIR}/versions.env"

BIN_DIR="${ROOT_DIR}/.bin"
mkdir -p "${BIN_DIR}"

ARCH="$(uname -m)"
case "${ARCH}" in
  x86_64)  GO_ARCH="amd64" ;;
  aarch64) GO_ARCH="arm64" ;;
  *) echo "Unsupported arch: ${ARCH}"; exit 1 ;;
esac

echo "[00-install-tools] Installing isolated CLIs into ${BIN_DIR} (${GO_ARCH})..."

# 1. kind
if [[ ! -x "${BIN_DIR}/kind" ]] || ! "${BIN_DIR}/kind" version | grep -q "${KIND_VERSION}"; then
  echo "  -> kind ${KIND_VERSION}"
  curl -fsSL -o "${BIN_DIR}/kind" \
    "https://kind.sigs.k8s.io/dl/${KIND_VERSION}/kind-linux-${GO_ARCH}"
  chmod +x "${BIN_DIR}/kind"
fi

# 2. kubectl
if [[ ! -x "${BIN_DIR}/kubectl" ]] || ! "${BIN_DIR}/kubectl" version --client 2>/dev/null | grep -q "${KUBECTL_VERSION}"; then
  echo "  -> kubectl ${KUBECTL_VERSION}"
  curl -fsSL -o "${BIN_DIR}/kubectl" \
    "https://dl.k8s.io/release/${KUBECTL_VERSION}/bin/linux/${GO_ARCH}/kubectl"
  chmod +x "${BIN_DIR}/kubectl"
fi

# 3. helm
if [[ ! -x "${BIN_DIR}/helm" ]] || ! "${BIN_DIR}/helm" version --short 2>/dev/null | grep -q "${HELM_VERSION}"; then
  echo "  -> helm ${HELM_VERSION}"
  TMP_DIR="$(mktemp -d)"
  curl -fsSL -o "${TMP_DIR}/helm.tar.gz" \
    "https://get.helm.sh/helm-${HELM_VERSION}-linux-${GO_ARCH}.tar.gz"
  tar -xzf "${TMP_DIR}/helm.tar.gz" -C "${TMP_DIR}"
  mv "${TMP_DIR}/linux-${GO_ARCH}/helm" "${BIN_DIR}/helm"
  chmod +x "${BIN_DIR}/helm"
  rm -rf "${TMP_DIR}"
fi

# 4. istioctl
if [[ ! -x "${BIN_DIR}/istioctl" ]] || ! "${BIN_DIR}/istioctl" version --remote=false 2>/dev/null | grep -q "${ISTIO_VERSION}"; then
  echo "  -> istioctl ${ISTIO_VERSION}"
  TMP_DIR="$(mktemp -d)"
  curl -fsSL -o "${TMP_DIR}/istio.tar.gz" \
    "https://github.com/istio/istio/releases/download/${ISTIO_VERSION}/istioctl-${ISTIO_VERSION}-linux-${GO_ARCH}.tar.gz"
  tar -xzf "${TMP_DIR}/istio.tar.gz" -C "${TMP_DIR}"
  mv "${TMP_DIR}/istioctl" "${BIN_DIR}/istioctl"
  chmod +x "${BIN_DIR}/istioctl"
  rm -rf "${TMP_DIR}"
fi

# 5. cilium CLI
if [[ ! -x "${BIN_DIR}/cilium" ]] || ! "${BIN_DIR}/cilium" version --client 2>/dev/null | grep -q "${CILIUM_CLI_VERSION}"; then
  echo "  -> cilium-cli ${CILIUM_CLI_VERSION}"
  TMP_DIR="$(mktemp -d)"
  curl -fsSL -o "${TMP_DIR}/cilium.tar.gz" \
    "https://github.com/cilium/cilium-cli/releases/download/${CILIUM_CLI_VERSION}/cilium-linux-${GO_ARCH}.tar.gz"
  tar -xzf "${TMP_DIR}/cilium.tar.gz" -C "${TMP_DIR}"
  mv "${TMP_DIR}/cilium" "${BIN_DIR}/cilium"
  chmod +x "${BIN_DIR}/cilium"
  rm -rf "${TMP_DIR}"
fi

echo "[00-install-tools] Done. Tip for your shell:"
echo "  export PATH=\"${BIN_DIR}:\$PATH\""
echo "  export KUBECONFIG=\"${ROOT_DIR}/.kubeconfig\""
