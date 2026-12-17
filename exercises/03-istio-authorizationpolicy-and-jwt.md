# Exercise 03 — Istio AuthorizationPolicy (`Preview` → `Enforce`), Path Normalization & JWT

**Platform Security Context (WAF Preview → Enforce & JWT):**
This mirrors the core edge/mesh hardening workflow:
1. Roll out rules in **Preview / Audit mode (`istio.io/dry-run: "true"`)**—analogous to Cloud Armor `preview: true` or AWS WAF `Count` mode—so legitimate traffic still gets `200 OK` while denied matches are logged as `"shadow_engine_result": "denied"` in Loki/Grafana.
2. Query aggregated logs in Loki/Grafana to spot false positives (e.g., `/healthz`), then enforce (`403 rbac_access_denied`).
3. Verify path normalization (`DECODE_AND_MERGE_SLASHES` in `istio-operator.yaml`) stops `//admin` and `/admin/..//admin` bypasses.
4. Enforce JWT validation (`RequestAuthentication` + `AuthorizationPolicy`) without modifying application code.

---

## Part A — Preview Mode (`dry-run`) → Loki/Grafana Review → `Enforce`

1. Open Grafana in another terminal (`make passwords`, then `make pf-grafana` → `http://<HOST_IP>:13000`) and navigate to **Dashboards → Platform Security → Platform Security: Traffic, Policy & Access Logs**.
2. Apply the policy in **Preview mode** (`istio.io/dry-run: "true"`):
   ```bash
   kubectl apply -f exercises/manifests/03-authz-dryrun.yaml
   sleep 2
   ```
3. Send both allowed (`GET /`) and would-be-denied (`POST /`, `GET /admin`) requests:
   ```bash
   kubectl -n demo-app exec deploy/frontend -c frontend -- wget -qO- http://backend.demo-app.svc.cluster.local/
   kubectl -n demo-app exec deploy/frontend -c frontend -- wget -qO- --post-data="x=1" http://backend.demo-app.svc.cluster.local/
   kubectl -n demo-app exec deploy/frontend -c frontend -- wget -qO- http://backend.demo-app.svc.cluster.local/admin
   ```
   All three return `200 OK`! Inspect Envoy logs (`shadow_engine_result: "denied"`) and Grafana's **Dry-Run / Preview Policy Audit Logs** panel:
   ```bash
   kubectl -n demo-app logs deploy/backend -c istio-proxy --tail=4 | grep '^{' | jq '{method, path, response_code, shadow_engine_result}'
   ```

### Your Challenge (Part A)
1. Copy `exercises/manifests/03-authz-dryrun.yaml` to `exercises/my-03-authz.yaml`, remove the `istio.io/dry-run: "true"` annotation (**Enforce** mode), replace the dry-run policy, and re-run the requests:
   ```bash
   kubectl delete -f exercises/manifests/03-authz-dryrun.yaml
   kubectl apply -f exercises/my-03-authz.yaml
   sleep 2
   ```
   * Confirm `GET /` returns `200`, while `POST /` and `GET /admin` return `403 Forbidden` (`rbac_access_denied`).
2. Test **path normalization bypasses**:
   ```bash
   kubectl -n demo-app exec deploy/frontend -c frontend -- wget -S -O- "http://backend.demo-app.svc.cluster.local//admin" 2>&1 | head -n 6
   kubectl -n demo-app exec deploy/frontend -c frontend -- wget -S -O- "http://backend.demo-app.svc.cluster.local/admin/..//admin" 2>&1 | head -n 6
   ```
   Confirm `DECODE_AND_MERGE_SLASHES` catches both (`403`), and run an aggregated top-N query in **Grafana → Explore → Loki**:
   ```logql
   topk(10, sum by (method, path, response_code_details) (count_over_time({container="istio-proxy"} |= "rbac_access_denied" | json [15m])))
   ```
3. **False positive fix:** Suppose an app team reports `/healthz` was blocked. Add `"/healthz"` to allowed `GET` paths in `exercises/my-03-authz.yaml` and verify `/healthz` returns `200` while `/admin` remains `403`.

---

## Part B — JWT Enforcement (`RequestAuthentication` + `AuthorizationPolicy`)

1. Generate a local RSA keypair, `jwks.json`, and signed RS256 test JWT:
   ```bash
   ./scripts/gen-jwt.sh
   ```
2. **Your Challenge (Part B):**
   * Create `exercises/my-03-jwt.yaml` with a `RequestAuthentication` targeting `app: backend`, `issuer: "https://sec-lab.local"`, and the inline contents of `.secrets/jwt/jwks.json`.
   * Remember the classic Istio trap: `RequestAuthentication` **only rejects invalid tokens (`401`)**—it still allows requests with **no** token unless `AuthorizationPolicy` requires `requestPrincipals`!
   * Add a second rule to `exercises/my-03-authz.yaml` allowing `GET /admin` when `requestPrincipals: ["https://sec-lab.local/*"]`.
   * Verify all three outcomes:
     * No token → **`403 Forbidden`**
     * Invalid token (`Bearer abc.def.ghi`) → **`401 Unauthorized`**
     * Valid token (`$(cat .secrets/jwt/token.jwt)`) → **`200 OK`**

---

## Cleanup Before Exercise 04
```bash
kubectl delete --ignore-not-found -f exercises/my-03-jwt.yaml -f exercises/my-03-authz.yaml -f exercises/manifests/03-authz-dryrun.yaml
```

<details>
<summary>Hints & Reference Solution for Part B (open only after trying)</summary>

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
        <PASTE .secrets/jwt/jwks.json INDENTED 8 SPACES>
```
And add to `AuthorizationPolicy` `rules:`:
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
