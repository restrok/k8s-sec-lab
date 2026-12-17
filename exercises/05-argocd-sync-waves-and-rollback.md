# Exercise 05 — ArgoCD Sync Waves, Environment Gates & GitOps Rollback

**Contexto Platform Security (GitOps & Gates):**
El puesto pide:
> *"GitOps with ArgoCD, and CI/CD with approvals and environment gates."*
> *"Roll out a baseline in non-production (Week 6), with a production rollout plan (Week 8), and write clear change plans with rollback."*

En `manifests/argocd/` ya tenés dos entornos listos para observar:
- `non-prod/`: `sync-wave` `-2` (Namespace), `-1` (NetworkPolicy), `0` (Deployment + Service), `1` (AuthorizationPolicy en `dry-run: "true"`), y en ArgoCD con `automated.selfHeal: true`.
- `prod/`: misma secuencia de `sync-wave`, pero `AuthorizationPolicy` **enforced** y **sin `automated:`** en el `Application` (manual sync / approval gate!).

---

## Paso 1 — Inicializar tu repo Git (o subirlo a un repo tuyo)
Para que ArgoCD sincronice desde Git:
1. Subí este directorio `~/k8s-sec-lab` a un repo GitHub tuyo (público o privado).
2. Abrí `exercises/manifests/05-argocd-apps.yaml` y reemplazá `<YOUR_USER>` por tu usuario.
3. Abrí la UI de ArgoCD en una terminal aparte:
   ```bash
   make pf-argocd
   # UI: http://127.0.0.1:18081  (usuario: admin, pass: make passwords)
   ```
4. Aplicá las dos `Application`:
   ```bash
   kubectl apply -f exercises/manifests/05-argocd-apps.yaml
   ```

---

## Tu Desafío
1. **Observar Sync Waves:** Mirá en la UI de ArgoCD cómo en `sec-baseline-nonprod` se crean en orden `-2 → -1 → 0 → 1` (¿por qué es crítico en seguridad que `NetworkPolicy` wave `-1` exista *antes* de que el `Deployment` wave `0` levante pods?).
2. **Probar `ignoreDifferences` vs `selfHeal: true`:**
   * Borrá manualmente la `AuthorizationPolicy` o el `NetworkPolicy` en `gitops-nonprod`:
     ```bash
     kubectl -n gitops-nonprod delete authorizationpolicy echo-api-policy
     ```
     Observá cómo `selfHeal: true` la recrea automáticamente en segundos.
   * Ahora escalá el Deployment manualmente a 2 réplicas:
     ```bash
     kubectl -n gitops-nonprod scale deploy/echo-api --replicas=2
     ```
     ¿Por qué ArgoCD **NO** lo vuelve a 1? (Mirar `ignoreDifferences` en `/spec/replicas` — típico cuando convive con HPA!).
3. **Environment Gate en `prod`:**
   * Hacé un cambio en `manifests/argocd/prod/stack.yaml` (ej. agregá un path o cambiá el texto a `gitops-prod-v2`), commiteá y pusheá a Git.
   * Refrescá en ArgoCD: `sec-baseline-prod` debe quedar en estado **`OutOfSync`** sin aplicarse solo hasta que un humano apruebe el `Sync`!
4. **Rollback limpio vía Git:**
   * En vez de usar `argocd app rollback` (que choca si después reactivás `auto-sync`), hacé `git revert HEAD && git push` y verificá cómo ArgoCD converge al estado anterior sano.
   * **Pregunta de entrevista:** ¿Por qué `ServerSideApply=true` y `SkipDryRunOnMissingResource=true` importan cuando mezclás CRDs de Gateway API / Istio con tus apps?
