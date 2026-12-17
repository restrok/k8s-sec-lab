# k8s-sec-lab — Kubernetes Platform Security & GitOps Lab

Laboratorio local liviano sobre `kind` (Kubernetes IN Docker) diseñado para practicar escenarios reales de Platform Security (NetworkPolicy, Istio mTLS/Authz, Gateway API, observabilidad de access logs y ArgoCD GitOps) sin interferir con servicios existentes en el host.

## Aislamiento y seguridad respecto a tu host
* **CLIs aislados en `./.bin/`**: `kind`, `kubectl`, `helm`, `istioctl` y `cilium` se descargan dentro de este proyecto (`make tools`), sin tocar `/usr/local/bin` ni `~/.kube/config` (usa `./.kubeconfig`).
* **Puertos seguros (solo `127.0.0.1`)**:
  * Gateway HTTP: `127.0.0.1:18080` → `NodePort 30080` *(evita `80`, `443`, `8080`, `8085`, `8001` en uso en el host)*
  * Gateway HTTPS: `127.0.0.1:18443` → `NodePort 30443`
  * Grafana UI (`make pf-grafana`): `127.0.0.1:13000`
  * ArgoCD UI (`make pf-argocd`): `127.0.0.1:18081`
  * Prometheus UI (`make pf-prometheus`): `127.0.0.1:19090`
* **Presupuesto de RAM optimizado (~3–4 GB):**
  * ArgoCD single-node sin `dex` ni `notifications-controller`.
  * Loki `SingleBinary` con `chunksCache` y `resultsCache` deshabilitados.
  * Prometheus server-only (sin Alertmanager/NodeExporter/KSM) scrapeando `istiod` + Envoy (`:15090/stats/prometheus`) con retención de `6h`.
  * Grafana Alloy DaemonSet reemplazando a Promtail (deprecado).

## Inicio rápido (paso a paso para aprender qué hace cada capa)
Podés levantar todo junto con `make up`, o **capa por capa** para entender cada pieza:

```bash
cd ~/k8s-sec-lab

# Opción A: paso a paso (recomendado para estudiar cada script)
make tools          # Instala binarios pinneados en ./.bin/
make cluster        # Crea cluster kind (1 control-plane + 1 worker, sin CNI)
make cilium         # Instala Cilium CNI (con socketLB.hostNamespaceOnly=true para Istio)
make istio          # Instala Gateway API CRDs + Istio (JSON logs + DECODE_AND_MERGE_SLASHES)
make argocd         # Instala ArgoCD liviano
make observability  # Instala Prometheus + Loki + Alloy + Grafana (dashboard + alertas)
make demo           # Despliega demo-app (mesh) y non-mesh (legacy-client)
make verify         # Verifica nodos, Cilium, Istio, tráfico base y logs en Loki

# Opción B: todo el ambiente base de una sola vez
make up
```

Para usar `kubectl` directamente en tu shell apuntando solo a este lab:
```bash
export PATH="$PWD/.bin:$PATH"
export KUBECONFIG="$PWD/.kubeconfig"
```

## Ejercicios prácticos (sin resolver — para que los rompas y arregles vos)
1. [01 — NetworkPolicy DNS & Cloud Metadata Egress Trap](exercises/01-networkpolicy-dns-egress-trap.md)
2. [02 — Istio mTLS `PERMISSIVE` → `STRICT` & Legacy Clients](exercises/02-istio-mtls-permissive-to-strict.md)
3. [03 — Istio `AuthorizationPolicy` (`dry-run` Preview → Enforce), Path Normalization & JWT](exercises/03-istio-authorizationpolicy-and-jwt.md)
4. [04 — Kubernetes Gateway API (`Gateway` + `HTTPRoute`) backed by Istio](exercises/04-gateway-api-routing.md)
5. [05 — ArgoCD Sync Waves, Environment Gates & Rollback](exercises/05-argocd-sync-waves-and-rollback.md)

## Limpieza
```bash
make down   # Borra únicamente el cluster kind 'sec-lab'
```

## Nota sobre límites del kernel (`inotify`)
Si al correr muchos pods ves errores de `too many open files` en kubelet/Alloy, tu límite actual de `fs.inotify.max_user_instances` es `128`. Podés subirlo temporalmente en Linux con:
```bash
sudo sysctl -w fs.inotify.max_user_instances=512
```
