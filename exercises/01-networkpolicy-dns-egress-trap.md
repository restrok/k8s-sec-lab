# Exercise 01 — NetworkPolicy DNS & Cloud Metadata Egress Trap

**Platform Security Context (GKE & EKS):**
When rolling out a baseline `NetworkPolicy` posture across `non-prod` and `prod` namespaces, the most common outage after applying a `default-deny` policy is silently breaking CoreDNS (`kube-dns`) lookups—and forgetting to block cloud metadata (`169.254.169.254/32`) on egress to mitigate SSRF.

---

## Step 1 — Verify Healthy Baseline Traffic
```bash
export PATH="$PWD/.bin:$PATH"
export KUBECONFIG="$PWD/.kubeconfig"
kubectl -n demo-app exec deploy/frontend -c frontend -- wget -qO- -T 3 http://backend.demo-app.svc.cluster.local/
```
You should see `hello-from-backend`.

## Step 2 — Apply the Trap (`default-deny-all`)
```bash
kubectl apply -f exercises/manifests/01-default-deny.yaml
```
Now re-test connectivity and DNS resolution:
```bash
kubectl -n demo-app exec deploy/frontend -c frontend -- wget -qO- -T 3 http://backend.demo-app.svc.cluster.local/
kubectl -n demo-app exec deploy/frontend -c frontend -- nslookup backend.demo-app.svc.cluster.local
```
> **Key Question:** Did the request fail at DNS, at `backend` Ingress, at `frontend` Egress, or all three? (Remember: Cilium enforces L3/L4 in both directions).

You can also watch Cilium drop packets live on the node hosting `frontend`:
```bash
kubectl -n demo-app get pod -o wide
kubectl -n kube-system get pod -l k8s-app=cilium -o wide
kubectl -n kube-system exec <cilium-pod-on-same-node> -- cilium-dbg monitor --type drop
```

---

## Your Challenge (Author the Fix Yourself)
Create your own `NetworkPolicy` manifests in `demo-app` (for example in `exercises/my-01-fix.yaml`) to achieve **all** of the following while keeping `default-deny-all` applied:

1. Allow pods in `demo-app` to send DNS queries (`UDP/53` and `TCP/53`) **only** to `kube-dns` in `kube-system`.
   * Hint: inspect namespace and pod labels with `kubectl get ns kube-system --show-labels` and `kubectl -n kube-system get pods -l k8s-app=kube-dns --show-labels`.
   * Watch out for the classic YAML `AND` vs `OR` trap: placing `- namespaceSelector:` and `podSelector:` under the **same** list item (`AND`) vs two separate `-` items (`OR`).
2. Allow `Egress` from `app: frontend` to `app: backend` on the container port (`5678` — note that `NetworkPolicy` evaluates post-DNAT `targetPort`, not Service port `80`).
3. Allow `Ingress` to `app: backend` **only** from `app: frontend` on port `5678`.
4. **Cloud Security Bonus (GKE/EKS):** Note how to open internet egress (`0.0.0.0/0`) safely for an external API while using `ipBlock.except` to block `169.254.169.254/32` (IMDS) and private RFC1918 ranges (`10.0.0.0/8`, `172.16.0.0/12`, `192.168.0.0/16`).

Verify that `frontend -> backend` returns `hello-from-backend`, while `non-mesh/legacy-client -> backend` **still times out**:
```bash
# Should succeed:
kubectl -n demo-app exec deploy/frontend -c frontend -- wget -qO- -T 3 http://backend.demo-app.svc.cluster.local/
# Should time out:
kubectl -n non-mesh exec deploy/legacy-client -- curl -m 3 http://backend.demo-app.svc.cluster.local/
```

---

## Cleanup Before Exercise 02
```bash
kubectl delete --ignore-not-found -f exercises/manifests/01-default-deny.yaml -f exercises/my-01-fix.yaml
```

<details>
<summary>Hints & Reference Solution (open only after trying)</summary>

* `NetworkPolicy` evaluates **post-DNAT** traffic, so `backend` requires port `5678` (its `targetPort`), not `80`.
```yaml
apiVersion: networking.k8s.io/v1
kind: NetworkPolicy
metadata:
  name: allow-dns
  namespace: demo-app
spec:
  podSelector: {}
  policyTypes: [Egress]
  egress:
    - to:
        - namespaceSelector:
            matchLabels:
              kubernetes.io/metadata.name: kube-system
          podSelector:
            matchLabels:
              k8s-app: kube-dns
      ports:
        - protocol: UDP
          port: 53
        - protocol: TCP
          port: 53
---
apiVersion: networking.k8s.io/v1
kind: NetworkPolicy
metadata:
  name: allow-frontend-to-backend
  namespace: demo-app
spec:
  podSelector:
    matchLabels:
      app: frontend
  policyTypes: [Egress]
  egress:
    - to:
        - podSelector:
            matchLabels:
              app: backend
      ports:
        - protocol: TCP
          port: 5678
---
apiVersion: networking.k8s.io/v1
kind: NetworkPolicy
metadata:
  name: allow-backend-from-frontend
  namespace: demo-app
spec:
  podSelector:
    matchLabels:
      app: backend
  policyTypes: [Ingress]
  ingress:
    - from:
        - podSelector:
            matchLabels:
              app: frontend
      ports:
        - protocol: TCP
          port: 5678
```
* Bonus IMDS block when allowing external egress:
```yaml
egress:
  - to:
      - ipBlock:
          cidr: 0.0.0.0/0
          except:
            - 169.254.169.254/32
            - 10.0.0.0/8
            - 172.16.0.0/12
            - 192.168.0.0/16
```
</details>
