# k8s-sec-lab — Kubernetes Platform Security & GitOps Lab

Lightweight local Kubernetes lab built on `kind` (Kubernetes IN Docker) to practice real-world Platform Security workflows: Cilium `NetworkPolicy` enforcement, Istio mTLS & L7 `AuthorizationPolicy` (`dry-run` preview → enforce), Kubernetes Gateway API, Envoy JSON access-log observability (Prometheus + Loki + Grafana Alloy + Grafana), and ArgoCD GitOps with sync waves and environment gates.

## Host Isolation & Resource Footprint
* **Isolated CLIs in `./.bin/`**: `kind`, `kubectl`, `helm`, `istioctl`, and `cilium` are downloaded locally into `./.bin/` (`make tools`) without modifying `/usr/local/bin` or `~/.kube/config` (uses `./.kubeconfig`).
* **Non-conflicting high ports** (configurable via `BIND_ADDR` in `Makefile`, defaults to `0.0.0.0` for LAN access — set `BIND_ADDR=127.0.0.1` for localhost-only):
  * Gateway HTTP: `18080` → `NodePort 30080` *(avoids common host ports `80`/`443`/`8080`)*
  * Gateway HTTPS: `18443` → `NodePort 30443`
  * Grafana UI (`make pf-grafana`): `13000`
  * ArgoCD UI (`make pf-argocd`): `18081`
  * Prometheus UI (`make pf-prometheus`): `19090`
* **Low-RAM tuning (~3.5 GB total for the full stack):**
  * Single-node ArgoCD with `dex` and `notifications-controller` disabled.
  * Loki `SingleBinary` with `chunksCache`, `resultsCache`, and rules sidecar disabled (`1Gi` local PVC).
  * Prometheus server-only (no Alertmanager/NodeExporter/KSM) scraping `istiod` and Envoy (`:15090/stats/prometheus`) with `6h` retention.
  * Grafana Alloy DaemonSet shipping container logs to Loki (replacing deprecated Promtail).

## Quick Start (Step-by-Step or All-in-One)
You can provision the entire baseline with `make up`, or run each layer individually to inspect how every component fits together:

```bash
cd ~/k8s-sec-lab

# Option A: step by step (recommended for learning each layer)
make tools          # Download pinned CLIs into ./.bin/
make cluster        # Create kind cluster (1 control-plane + 1 worker, disableDefaultCNI=true)
make cilium         # Install Cilium CNI (with socketLB.hostNamespaceOnly=true for Istio)
make istio          # Install Gateway API CRDs + Istio (JSON logs + DECODE_AND_MERGE_SLASHES)
make argocd         # Install lightweight single-node ArgoCD
make observability  # Install Prometheus + Loki + Alloy + Grafana (dashboard + alert rules)
make demo           # Deploy demo-app (mesh) and non-mesh (legacy-client) baseline workloads
make verify         # Check nodes, Cilium, Istio, baseline traffic, and Loki log ingestion

# Option B: deploy the entire baseline stack at once
make up
```

To point `kubectl` in your shell exclusively to this lab:
```bash
export PATH="$PWD/.bin:$PATH"
export KUBECONFIG="$PWD/.kubeconfig"
```

## Hands-On Exercises (Unsolved Challenges)
Each exercise provides a scenario, a safe trap or starting manifest, observation commands, and a challenge to author the fix yourself before checking the reference solution:

1. [01 — NetworkPolicy DNS & Cloud Metadata Egress Trap](exercises/01-networkpolicy-dns-egress-trap.md)
2. [02 — Istio mTLS `PERMISSIVE` → `STRICT` & Legacy Clients](exercises/02-istio-mtls-permissive-to-strict.md)
3. [03 — Istio `AuthorizationPolicy` (`dry-run` Preview → Enforce), Path Normalization & JWT](exercises/03-istio-authorizationpolicy-and-jwt.md)
4. [04 — Kubernetes Gateway API (`Gateway` + `HTTPRoute`) backed by Istio](exercises/04-gateway-api-routing.md)
5. [05 — ArgoCD Sync Waves, Environment Gates & Rollback](exercises/05-argocd-sync-waves-and-rollback.md)

## Pause, Resume & Cleanup
```bash
# Pause lab containers without losing state (frees ~3.5 GB RAM)
docker stop sec-lab-control-plane sec-lab-worker

# Resume later and refresh kubeconfig port
docker start sec-lab-control-plane sec-lab-worker
kind export kubeconfig --name sec-lab --kubeconfig "$PWD/.kubeconfig"

# Delete only the 'sec-lab' kind cluster
make down
```

## Linux Kernel Note (`inotify`)
If Envoy sidecars or Alloy report `failed to create fsnotify watcher: too many open files`, raise `fs.inotify.max_user_instances` on your Linux host (default on many distros is `128`):
```bash
sudo sysctl -w fs.inotify.max_user_instances=512
```
