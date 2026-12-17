# Exercise 02 — Istio mTLS: `PERMISSIVE` → `STRICT` & Legacy Clients

**Contexto entrevista:**
En un cluster multi-tenant que ya corre en producción, activar mTLS `STRICT` de golpe rompe clientes fuera del mesh (cronjobs legacy, healthchecks externos, pods sin sidecar). Necesitás saber diagnosticar el error exacto, usar `PERMISSIVE` durante la migración y hacer excepciones por puerto (`portLevelMtls`) o enrutar vía Gateway.

---

## Paso 1 — Baseline bajo `PERMISSIVE` (por defecto en Istio)
Probá llamar a `demo-app/backend` desde `non-mesh/legacy-client` (que **no** tiene sidecar Envoy):
```bash
kubectl -n non-mesh exec deploy/legacy-client -- curl -i -m 5 http://backend.demo-app.svc.cluster.local/
```
Y desde `demo-app/frontend` (que **sí** tiene sidecar Envoy):
```bash
kubectl -n demo-app exec deploy/frontend -c frontend -- wget -qO- http://backend.demo-app.svc.cluster.local/
```
Ambos funcionan. ¿Por qué? Podés inspeccionar los logs JSON del sidecar de `backend`:
```bash
kubectl -n demo-app logs deploy/backend -c istio-proxy --tail=5
```
Fijate en el campo `connection_termination_details` o `downstream_tls_version` (el tráfico de `frontend` viene con TLS/SPIFFE, el de `legacy-client` en plaintext).

## Paso 2 — Activar `PeerAuthentication` `STRICT`
```bash
kubectl apply -f exercises/manifests/02-mtls-strict.yaml
```
Volvé a probar desde `legacy-client`:
```bash
kubectl -n non-mesh exec deploy/legacy-client -- curl -v -m 5 http://backend.demo-app.svc.cluster.local/
```
> **Observá:** ¿Qué error devuelve `curl` (`Recv failure: Connection reset by peer` / `56` / `503`)? Mirá los logs de `backend` (`-c istio-proxy`) y confirmá que `frontend -> backend` sigue funcionando normalmente.

---

## Tu Desafío
Tenés que permitir que **solo el puerto `5678` de `backend`** (o un workload específico usando `selector.matchLabels`) acepte tráfico `PERMISSIVE` temporalmente mientras migrás `legacy-client`, manteniendo `STRICT` para el resto del namespace `demo-app`:

1. Escribí un `PeerAuthentication` con `selector` para `app: backend` que use `portLevelMtls` en el `targetPort` (`5678`) en modo `PERMISSIVE` (¡ojo! `portLevelMtls` usa el **container/targetPort**, igual que `NetworkPolicy`).
2. Verificá que `legacy-client -> backend` vuelve a responder `200 OK`, mientras cualquier otro pod nuevo en `demo-app` sigue exigiendo `STRICT`.
3. **Pregunta de entrevista:** ¿Por qué en un entorno real es mejor **no** dejar `portLevelMtls: PERMISSIVE` permanente y en cambio meter a `legacy-client` al mesh o exponer `backend` detrás de un Istio/Gateway API `Gateway` + `AuthorizationPolicy`?

---

## Limpieza antes del siguiente ejercicio
```bash
kubectl delete -f exercises/manifests/02-mtls-strict.yaml
# y borrá tu PeerAuthentication de prueba si creaste uno
```

<details>
<summary>Pista y solución de referencia</summary>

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
```
*(Asegurate de que `default-strict` y este recurso no compitan sobre el mismo selector o usá `backend-migration-exception` junto con `default-strict`: en Istio, una política workload-specific tiene prioridad sobre la namespace-wide).*
</details>
