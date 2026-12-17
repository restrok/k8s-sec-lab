# Exercise 04 — Kubernetes Gateway API (`Gateway` + `HTTPRoute`) backed by Istio

**Platform Security Context:**
Modern GKE and EKS clusters are migrating from vendor-annotated `Ingress` resources to **Kubernetes Gateway API** (`GatewayClass`, `Gateway`, `HTTPRoute`), separating responsibilities: **Platform/Security** owns the `Gateway` (listeners, TLS, route namespace policies, edge WAF/Authz), while **application teams** own `HTTPRoute`s.

---

## The `kind` Gotcha with Gateway API
When you create a `Gateway` with `gatewayClassName: istio`, Istio provisions a Deployment and a `LoadBalancer` Service. On `kind` without a cloud load-balancer controller, `LoadBalancer` stays `<pending>`.
To keep host ports clean (`18080` → `NodePort 30080`), apply the infrastructure ConfigMap first:
```bash
kubectl apply -f exercises/manifests/04-gateway-nodeport-cm.yaml
```

---

## Your Challenge
Write `exercises/my-04-gateway.yaml` in namespace `demo-app` containing (`apiVersion: gateway.networking.k8s.io/v1`):

1. A **`Gateway`** named `sec-lab-gateway`:
   * `gatewayClassName: istio`
   * `infrastructure.parametersRef` pointing to `gw-nodeport-options` (`group: ""`, `kind: ConfigMap`, `name: gw-nodeport-options`)
   * `listeners`: HTTP on port `80`, `protocol: HTTP`, with `allowedRoutes.namespaces.from: Same`
2. An **`HTTPRoute`** (`api-and-root`) attached to `sec-lab-gateway` routing `/api` and `/` (`PathPrefix`) to Service `frontend` on port `80`.
3. **Advanced Bonus:** Add a second `HTTPRoute` (`legacy-route`) matching `/legacy` **only when** header `X-Env: canary` is present, returning a `RequestRedirect` `301` to `/`.

### Verify From Host or LAN
```bash
kubectl apply --dry-run=server -f exercises/my-04-gateway.yaml
kubectl apply -f exercises/my-04-gateway.yaml
sleep 5
kubectl -n demo-app get gateway,httproute,pods,svc
curl -i http://127.0.0.1:18080/
curl -i http://127.0.0.1:18080/api/
curl -i -H "X-Env: canary" http://127.0.0.1:18080/legacy
```
*(Notice why `frontend`'s nginx config in `manifests/demo/workloads.yaml` uses `proxy_http_version 1.1;`: nginx defaults to `HTTP/1.0` for `proxy_pass`, which Envoy rejects with `426 Upgrade Required`!).*

Check Grafana to confirm both Prometheus `istio_requests_total` metrics and Loki JSON logs from `sec-lab-gateway-istio-*` appear!

<details>
<summary>Hints & Reference Solution (open only after trying)</summary>

```yaml
apiVersion: gateway.networking.k8s.io/v1
kind: Gateway
metadata:
  name: sec-lab-gateway
  namespace: demo-app
spec:
  gatewayClassName: istio
  infrastructure:
    parametersRef:
      group: ""
      kind: ConfigMap
      name: gw-nodeport-options
  listeners:
    - name: http
      port: 80
      protocol: HTTP
      allowedRoutes:
        namespaces:
          from: Same
---
apiVersion: gateway.networking.k8s.io/v1
kind: HTTPRoute
metadata:
  name: api-and-root
  namespace: demo-app
spec:
  parentRefs:
    - name: sec-lab-gateway
  rules:
    - matches:
        - path:
            type: PathPrefix
            value: /api
        - path:
            type: PathPrefix
            value: /
      backendRefs:
        - name: frontend
          port: 80
---
apiVersion: gateway.networking.k8s.io/v1
kind: HTTPRoute
metadata:
  name: legacy-route
  namespace: demo-app
spec:
  parentRefs:
    - name: sec-lab-gateway
  rules:
    - matches:
        - path:
            type: PathPrefix
            value: /legacy
          headers:
            - name: X-Env
              value: canary
      filters:
        - type: RequestRedirect
          requestRedirect:
            path:
              type: ReplacePrefixMatch
              replacePrefixMatch: /
            statusCode: 301
```
</details>
