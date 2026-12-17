# Exercise 05 — ArgoCD Sync Waves, Environment Gates & GitOps Rollback

**Platform Security Context (GitOps & Environment Gates):**
Security baselines should roll out through GitOps with clear promotion gates: automated drift correction in `non-prod` (with `dry-run` rules first) and explicit human approval gates in `prod` (enforced rules), backed by clean Git-based rollbacks.

In `manifests/argocd/`, two environments are modeled:
* `non-prod/`: `sync-wave` `-2` (`Namespace`) → `-1` (`NetworkPolicy` allowing DNS `:53` and `istiod:15012` so new sidecars can bootstrap mTLS/xDS!) → `0` (`Deployment` + `Service`) → `1` (`AuthorizationPolicy` with `istio.io/dry-run: "true"`), synced with `automated.selfHeal: true`.
* `prod/`: identical `sync-wave` ordering, with `AuthorizationPolicy` **enforced** and **no `automated:` sync** (manual approval gate in ArgoCD).

---

## Step 1 — Push to GitHub & Open ArgoCD UI
1. Push this repository to your GitHub account (public, or private using a read-only GitHub App / Deploy Key / PAT in ArgoCD).
2. Copy `exercises/manifests/05-argocd-apps.yaml` to `exercises/my-05-argocd-apps.yaml` and replace `<YOUR_USER>` with your GitHub username.
3. Open ArgoCD UI in another terminal:
   ```bash
   make passwords
   make pf-argocd   # http://<HOST_IP>:18081 (user: admin)
   ```
4. Apply both ArgoCD `Application` resources:
   ```bash
   kubectl apply -f exercises/my-05-argocd-apps.yaml
   ```

---

## Your Challenge
1. **Inspect Sync Waves:** In ArgoCD UI, watch `sec-baseline-nonprod` apply `-2 → -1 → 0 → 1`.
   * *Why does `NetworkPolicy` (wave `-1`) also need egress to `istio-system` (`app: istiod`, TCP `15012`)?* Because when the pod starts in wave `0`, its native `istio-proxy` sidecar must reach `istiod` for xDS config and mTLS certificate signing—otherwise it hangs at `Init:1/2`!
2. **Test `selfHeal: true` vs `ignoreDifferences`:**
   * Delete the security policy manually in `gitops-nonprod` and watch ArgoCD self-heal it within seconds:
     ```bash
     kubectl -n gitops-nonprod delete authorizationpolicy echo-api-policy
     kubectl -n gitops-nonprod get authorizationpolicy -w
     ```
   * Scale the Deployment manually to 2 replicas (simulating an HPA):
     ```bash
     kubectl -n gitops-nonprod scale deploy/echo-api --replicas=2
     ```
     Notice ArgoCD **keeps** 2 replicas and stays `Synced` because `ignoreDifferences` ignores `/spec/replicas`.
3. **Production Approval Gate:**
   * In ArgoCD UI, verify `sec-baseline-prod` stays `OutOfSync` until you explicitly click **SYNC → SYNCHRONIZE**.
4. **Clean GitOps Rollback:**
   * Change `gitops-nonprod-v1` → `gitops-nonprod-v2` in `manifests/argocd/non-prod/stack.yaml`, commit, and `git push`. Wait for ArgoCD to sync `v2`.
   * Roll back cleanly via Git (preserving full audit history):
     ```bash
     git revert HEAD --no-edit && git push
     ```
   * *Why do `ServerSideApply=true` and `SkipDryRunOnMissingResource=true` matter?* They prevent dry-run/field-manager failures when mixing apps with custom CRDs (Istio, Gateway API) or large manifests.
