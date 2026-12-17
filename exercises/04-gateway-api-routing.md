# Exercise 04 — Kubernetes Gateway API (`Gateway` + `HTTPRoute`) backed by Istio

**Contexto entrevista:**
El puesto pide explícitamente *"Hands-on with Istio or another service mesh, the Kubernetes Gateway API and nginx ingress"*.
En GKE/EKS modernos se está migrando de `Ingress` (anotaciones propietarias de nginx/ALB/GCE) a **Kubernetes Gateway API** (`GatewayClass`, `Gateway`, `HTTPRoute`), porque separa roles: **Platform/Security** controla el `Gateway` (listeners, TLS, WAF/Authz), y los **equipos de producto** controlan sus `HTTPRoute`.

---

## El gotcha de `kind` con Gateway API
Cuando creás un `Gateway` con `gatewayClassName: istio`, Istio crea automáticamente un Deployment y un `Service` tipo `LoadBalancer`. En `kind` sin cloud controller, ese `Service` queda en `<pending>` para siempre.
Para que funcione sin tocar tus puertos del homelab (`80/443/8080`), ya mapeamos `127.0.0.1:18080 -> NodePort 30080` en `kind-config.yaml`.

1. Aplicá el ConfigMap de infraestructura que le indica a Istio usar `NodePort 30080`:
   ```bash
   kubectl apply -f exercises/manifests/04-gateway-nodeport-cm.yaml
   ```

---

## Tu Desafío
Escribí un manifiesto `exercises/my-04-gateway.yaml` en el namespace `demo-app` que cree:

1. Un recurso **`Gateway`** (`gateway.networking.k8s.io/v1`):
   * `name: sec-lab-gateway`
   * `gatewayClassName: istio`
   * `infrastructure.parametersRef` apuntando al ConfigMap `gw-nodeport-options` (`group: ""`, `kind: ConfigMap`, `name: gw-nodeport-options`)
   * `listeners`: HTTP en puerto `80`, `protocol: HTTP`, permitiendo rutas del mismo namespace (`Same`).
2. Un recurso **`HTTPRoute`** (`gateway.networking.k8s.io/v1`):
   * `parentRefs` apuntando a `sec-lab-gateway`
   * Enrutando `/api` (PathPrefix `/api`) y `/` hacia el Service `frontend` en el puerto `80`.
   * **Opcional avanzado:** Agregá otra regla que haga match con `headers: [name: X-Env, value: canary]` o redirija `/legacy` con `RequestRedirect` `301`.

### Verificación desde tu máquina host (puerto seguro `18080`)
```bash
kubectl -n demo-app get gateway sec-lab-gateway
kubectl -n demo-app get svc sec-lab-gateway-istio
curl -i http://127.0.0.1:18080/
curl -i http://127.0.0.1:18080/api/
```
Luego abrí Grafana y confirmá que **las métricas `istio_requests_total` y los logs JSON del pod `sec-lab-gateway-istio-*` aparecen en Loki**!

> **Bonus Seguridad (Edge Policy):** ¿Podés aplicar una `AuthorizationPolicy` directamente sobre el `Gateway` usando `targetRefs` (`kind: Gateway`, `group: gateway.networking.k8s.io`, `name: sec-lab-gateway`) en vez de `selector.matchLabels`? ¡Probalo bloqueando `User-Agent` o un header específico en el borde!

<details>
<summary>Pistas y solución de referencia</summary>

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
  name: frontend-route
  namespace: demo-app
spec:
  parentRefs:
    - name: sec-lab-gateway
  rules:
    - matches:
        - path:
            type: PathPrefix
            value: /
      backendRefs:
        - name: frontend
          port: 80
```
</details>
