# Exercise 02 — Istio mTLS: `PERMISSIVE` → `STRICT` & Legacy Clients

**Platform Security Context:**
In a live multi-tenant cluster, flipping `PeerAuthentication` straight to `STRICT` breaks non-meshed callers (legacy cronjobs, external health checks, uninjected namespaces). You need to diagnose the failure, apply temporary port-level exceptions during migration, and pair them with L3/L4 `NetworkPolicy` so plaintext access isn't left wide open.

---

## Step 1 — Baseline Under Default `PERMISSIVE` Mode
Call `demo-app/backend` from `non-mesh/legacy-client` (which has **no** Envoy sidecar) and from `demo-app/frontend` (which **does** have an Envoy sidecar):
```bash
kubectl -n non-mesh exec deploy/legacy-client -- curl -i -m 5 http://backend.demo-app.svc.cluster.local/
kubectl -n demo-app exec deploy/frontend -c frontend -- wget -qO- http://backend.demo-app.svc.cluster.local/
```
Both succeed. Inspect `backend`'s `istio-proxy` JSON logs (`requested_server_name` is populated for mTLS calls from `frontend`, `null` for plaintext calls from `legacy-client`):
```bash
kubectl -n demo-app logs deploy/backend -c istio-proxy --tail=5
```

## Step 2 — Flip `demo-app` to `PeerAuthentication` `STRICT`
```bash
kubectl apply -f exercises/manifests/02-mtls-strict.yaml
sleep 2
```
Re-test from `legacy-client` and `frontend`:
```bash
kubectl -n non-mesh exec deploy/legacy-client -- curl -v -m 5 http://backend.demo-app.svc.cluster.local/
kubectl -n demo-app exec deploy/frontend -c frontend -- wget -qO- http://backend.demo-app.svc.cluster.local/
```
> **Observe:** `frontend -> backend` still works (`200 OK`), while `legacy-client` fails with `curl: (56) Recv failure: Connection reset by peer` (unlike Exercise 01's `Connection timed out`, TCP connected and Envoy reset the plaintext connection).

---

## Your Challenge
Temporarily allow `legacy-client` to reach **only port `5678` of `app: backend`** in `PERMISSIVE` mode while keeping `STRICT` everywhere else in `demo-app`, **and** prevent arbitrary pods in other namespaces from using that plaintext exception:

1. Create `exercises/my-02-fix.yaml` with a workload-scoped `PeerAuthentication` selecting `app: backend`, setting `mtls.mode: STRICT` and `portLevelMtls` for container port `5678: mode: PERMISSIVE`.
2. Add a `NetworkPolicy` in `demo-app` restricting `Ingress` to `app: backend` port `5678` strictly to `app: frontend` (same namespace) and `app: legacy-client` (in namespace `non-mesh`).
3. Verify with `istioctl x describe pod` and re-test both callers.

```bash
istioctl x describe pod -n demo-app $(kubectl -n demo-app get pod -l app=backend -o jsonpath='{.items[0].metadata.name}')
```

---

## Cleanup Before Exercise 03
```bash
kubectl delete --ignore-not-found -f exercises/manifests/02-mtls-strict.yaml -f exercises/my-02-fix.yaml
```

<details>
<summary>Hints & Reference Solution (open only after trying)</summary>

```yaml
apiVersion: security.istio.io/v1
kind: PeerAuthentication
metadata:
  name: backend-migration-exception
  namespace: demo-app
spec:
  selector:
    matchLabels:
      app: backend
  mtls:
    mode: STRICT
  portLevelMtls:
    5678:
      mode: PERMISSIVE
---
apiVersion: networking.k8s.io/v1
kind: NetworkPolicy
metadata:
  name: allow-ingress-backend
  namespace: demo-app
spec:
  podSelector:
    matchLabels:
      app: backend
  policyTypes:
    - Ingress
  ingress:
    - from:
        - podSelector:
            matchLabels:
              app: frontend
        - namespaceSelector:
            matchLabels:
              kubernetes.io/metadata.name: non-mesh
          podSelector:
            matchLabels:
              app: legacy-client
      ports:
        - protocol: TCP
          port: 5678
```
</details>
