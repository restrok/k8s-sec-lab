# Exercise 01 — NetworkPolicy DNS & Cloud Metadata Egress Trap

**Contexto Platform Security (GKE & EKS):**
En la semana 6 te piden desplegar una baseline de Kubernetes `NetworkPolicy` en `non-prod` y `prod`. El error más común en producción al aplicar `default-deny` en `Egress` es romper silenciosamente CoreDNS (`kube-dns`) y olvidarse de bloquear el metadata endpoint de cloud (`169.254.169.254/32`) para mitigar SSRF.

---

## Paso 1 — Verificar tráfico sano antes de romper nada
```bash
export KUBECONFIG=~/.kubeconfig # o export KUBECONFIG=$PWD/.kubeconfig
kubectl -n demo-app exec deploy/frontend -c frontend -- wget -qO- -T 3 http://backend.demo-app.svc.cluster.local/
```
Deberías ver `hello-from-backend`.

## Paso 2 — Aplicar la trampa (`default-deny-all`)
```bash
kubectl apply -f exercises/manifests/01-default-deny.yaml
```
Ahora probá de nuevo (con timeout corto):
```bash
kubectl -n demo-app exec deploy/frontend -c frontend -- wget -qO- -T 3 http://backend.demo-app.svc.cluster.local/
```
Y probá resolución DNS explícita:
```bash
kubectl -n demo-app exec deploy/frontend -c frontend -- nslookup backend.demo-app.svc.cluster.local
```
> **Pregunta clave:** ¿Falló por DNS, por Ingress en `backend`, por Egress en `frontend`, o por los tres? (Pista: Cilium está aplicando L3/L4 en ambos sentidos).

También podés ver los paquetes dropeados en tiempo real con Cilium:
```bash
kubectl -n kube-system exec ds/cilium -- hubble observe --namespace demo-app --verdict DROPPED -f
```
*(Si `hubble observe` dice que no hay socket o preferís `cilium monitor`, probá `kubectl -n kube-system exec ds/cilium -- cilium-dbg monitor --type drop`).*

---

## Tu Desafío (escribí los YAML vos)
Creá tus propias `NetworkPolicy` en `demo-app` (por ejemplo en `exercises/my-01-fix.yaml`) para lograr **todo** esto manteniendo `default-deny-all`:

1. Permitir que cualquier pod en `demo-app` haga queries DNS (`UDP/53` y `TCP/53`) **únicamente** hacia `kube-dns` en el namespace `kube-system`.
   * Pista: mirá las labels del namespace `kube-system` (`kubectl get ns kube-system --show-labels`) y de `kube-dns` (`kubectl -n kube-system get pods -l k8s-app=kube-dns --show-labels`).
2. Permitir `Egress` desde `app: frontend` hacia `app: backend` en el puerto del contenedor (`5678`, ojo: `NetworkPolicy` evalúa `targetPort`, no el puerto `80` del Service!).
3. Permitir `Ingress` en `app: backend` **solo** desde `app: frontend` en el puerto `5678`.
4. **Bonus Cloud Security (GKE/EKS):** Agregá una regla o verificá que si en el futuro abrís Egress a `0.0.0.0/0` (por ejemplo para una API externa), uses `ipBlock.except` para bloquear `169.254.169.254/32` (IMDS) y rangos privados RFC1918 (`10.0.0.0/8`, `172.16.0.0/12`, `192.168.0.0/16`) según corresponda.

Verificá que `frontend -> backend` vuelve a dar `hello-from-backend`, pero que `non-mesh/legacy-client -> backend` **sigue bloqueado** por `NetworkPolicy`!

```bash
# Debe funcionar:
kubectl -n demo-app exec deploy/frontend -c frontend -- wget -qO- -T 3 http://backend.demo-app.svc.cluster.local/
# Debe fallar (timeout):
kubectl -n non-mesh exec deploy/legacy-client -- curl -m 3 http://backend.demo-app.svc.cluster.local/
```

---

## Limpieza antes del siguiente ejercicio
```bash
kubectl delete -f exercises/manifests/01-default-deny.yaml
# y borrá tu YAML de fix si no querés que interfiera con el ejercicio 02:
# kubectl delete -f exercises/my-01-fix.yaml
```

<details>
<summary>Pistas y solución de referencia (abrir solo después de intentarlo)</summary>

* `NetworkPolicy` evalúa tráfico **post-DNAT** (después de resolver el `Service`), por eso en `backend` el puerto real del pod es `5678` (no `80`) y en `kube-dns` suele ser `53`.
* Para permitir DNS sin abrir todo `kube-system`, usá `namespaceSelector` + `podSelector`:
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
---
apiVersion: networking.k8s.io/v1
kind: NetworkPolicy
metadata:
  name: allow-frontend-egress-backend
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
```
* Bonus IMDS block si abrís salida a internet:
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
