# Exercise 03 — Istio AuthorizationPolicy (Preview → Enforce), Path Normalization & JWT

**Contexto Platform Security (WAF Preview → Enforce & JWT):**
El JD dice literalmente:
> *"Review the WAF rule sets against real traffic and move the safe ones from preview to enforced."*
> *"Close access-log gaps ... and deliver a traffic and WAF dashboard with alerts (Grafana, Loki, Prometheus)."*

En este ejercicio vas a practicar exactamente ese ciclo usando:
1. **`istio.io/dry-run: "true"`** (modo *Preview/Count*: no bloquea, pero loguea `shadow_denied` en Loki).
2. **`DECODE_AND_MERGE_SLASHES`** (ya configurado en `istio-operator.yaml` para evitar bypasses tipo `//admin` o `/admin/../`).
3. **`RequestAuthentication` + `AuthorizationPolicy` con JWT** (generado localmente sin levantar un Keycloak pesado).

---

## Parte A — Modo Preview (`dry-run`) → Analizar falsos positivos en Loki → `Enforce`

1. Aplicá la política en **modo preview** (`istio.io/dry-run: "true"`):
   ```bash
   kubectl apply -f exercises/manifests/03-authz-dryrun.yaml
   ```
2. Generá tráfico "legítimo" y "no permitido" desde `frontend`:
   ```bash
   # Permitido (GET /):
   kubectl -n demo-app exec deploy/frontend -c frontend -- wget -qO- http://backend.demo-app.svc.cluster.local/
   # Violaría la regla (POST / y GET /admin):
   kubectl -n demo-app exec deploy/frontend -c frontend -- wget -qO- --post-data="x=1" http://backend.demo-app.svc.cluster.local/
   kubectl -n demo-app exec deploy/frontend -c frontend -- wget -qO- http://backend.demo-app.svc.cluster.local/admin
   ```
   **Observá:** Todavía devuelven `200 OK` porque está en `dry-run`!
3. Abrí Grafana (`make pf-grafana` → `http://127.0.0.1:13000`, `make passwords`) y mirá el panel **"Dry-Run / Preview Policy Audit Logs (shadow_denied)"** en el dashboard *Platform Security: Traffic, Policy & Access Logs* (o mirá `kubectl -n demo-app logs deploy/backend -c istio-proxy --tail=10`).
   Deberías ver el evento marcado por Envoy (`shadow_denied` / `response_details`) sin haber tirado el servicio abajo.

### Tu Desafío (Parte A)
1. Quitá la anotación `istio.io/dry-run: "true"` (pasá la política a **Enforce**) y volvé a correr los `wget` de arriba.
   * Confirmá que `GET /` sigue dando `200`, mientras `POST /` y `GET /admin` ahora devuelven `403 Forbidden` (`RBAC: access denied`).
2. Probá un **intento de path-traversal / normalization bypass**:
   ```bash
   kubectl -n demo-app exec deploy/frontend -c frontend -- wget -S -O- "http://backend.demo-app.svc.cluster.local//admin" 2>&1 | head -n 10
   kubectl -n demo-app exec deploy/frontend -c frontend -- wget -S -O- "http://backend.demo-app.svc.cluster.local/admin/..//admin" 2>&1 | head -n 10
   ```
   ¿Qué pasa gracias a `DECODE_AND_MERGE_SLASHES`? Verificá los `403` tanto en la gráfica de Prometheus (`istio_requests_total`) como en Loki (`rbac_access_denied`).
3. Suponé que `/healthz` en realidad era un **falso positivo** que la regla bloqueó y un probe lo necesita: actualizá tu `AuthorizationPolicy` para permitir `GET /healthz` también.

---

## Parte B — Autenticación JWT (`RequestAuthentication` + `AuthorizationPolicy`)

1. Generá un par de claves RSA, un `jwks.json` y un JWT válido localmente:
   ```bash
   ./scripts/gen-jwt.sh
   ```
2. **Tu Desafío (Parte B):**
   * Creá un recurso `RequestAuthentication` en `demo-app` apuntando a `app: backend` con `issuer: "https://sec-lab.local"` y `jwks:` pegando el JSON de `.secrets/jwt/jwks.json`.
   * Actualizá tu `AuthorizationPolicy` para exigir `requestPrincipals: ["*"]` (o `["https://sec-lab.local/*"]`) en `/admin`.
   * Verificá:
     - `GET /admin` **sin** header `Authorization: Bearer ...` → `403`
     - `GET /admin` **con** token inválido (`Bearer abc.def.ghi`) → `401` (rechazado por `RequestAuthentication` antes de Authz!)
     - `GET /admin` **con** el token de `.secrets/jwt/token.jwt` → `200 OK`!

---

## Limpieza antes del siguiente ejercicio
```bash
kubectl delete -f exercises/manifests/03-authz-dryrun.yaml
# y borrá tu RequestAuthentication / AuthorizationPolicy editada si hace falta
```

<details>
<summary>Pistas y solución de referencia para Parte B</summary>

```yaml
apiVersion: security.istio.io/v1
kind: RequestAuthentication
metadata:
  name: backend-jwt
  namespace: demo-app
spec:
  selector:
    matchLabels:
      app: backend
  jwtRules:
    - issuer: "https://sec-lab.local"
      jwks: |
        <PEGAR CONTENIDO DE .secrets/jwt/jwks.json>
```
Y en `AuthorizationPolicy`:
```yaml
    - from:
        - source:
            requestPrincipals: ["https://sec-lab.local/*"]
      to:
        - operation:
            methods: ["GET"]
            paths: ["/admin"]
```
</details>
