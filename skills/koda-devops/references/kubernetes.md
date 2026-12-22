# Kubernetes и kubectl

Руководство по ежедневной работе с Kubernetes: контексты, архитектура, манифесты, диагностика, сеть, хранилище, безопасность и обновления. Версии и уязвимости сверяй с [документацией Kubernetes](https://kubernetes.io/docs/) и [релизами](https://github.com/kubernetes/kubernetes/releases), а не с фиксированными номерами.

## Шаг 1. Определи клиент, кластер и контекст

```sh
kubectl version --client
kubectl version
kubectl config get-contexts
kubectl config current-context
kubectl config view --minify
kubectl cluster-info
kubectl get nodes -o wide
kubectl api-resources --namespaced=true | head
```

Проверь:
- к какому кластеру и пространству имён относится текущий контекст (`kubectl config view --minify -o jsonpath='{..namespace}'`);
- расхождение версий клиента и сервера (kubectl поддерживает отклонение в пределах одной минорной версии, но перед обновлением клиента проверяй политику версий в документации);
- используемый `KUBECONFIG` и наличие нескольких файлов;
- наличие `metrics-server` для `kubectl top`, ingress-контроллера и CNI, поддерживающего `NetworkPolicy`.

Перед любым изменением зафиксируй контекст и пространство имён явно:

```sh
kubectl --context prod-cluster -n payments get pods
```

## Шаг 2. Архитектура кластера

- **Control plane:** `kube-apiserver` (точка входа для всех запросов), `etcd` (хранилище состояния), `kube-scheduler` (выбор узла для пода), `kube-controller-manager` (контроллеры Deployment, ReplicaSet, Node и другие), `cloud-controller-manager` (интеграция с облаком).
- **Узлы (Node):** `kubelet` (запуск подов, пробы), `kube-proxy` или eBPF-замена (правила Service), container runtime (containerd, CRI-O).
- **Объекты:** Pod — минимальная единица запуска; ReplicaSet управляет репликами; Deployment — декларативное обновление stateless-приложений; StatefulSet — стабильные имена и диски; DaemonSet — по поду на узел; Job и CronJob — задачи; Service — стабильный адрес и балансировка; Ingress — HTTP-маршрутизация; ConfigMap и Secret — конфигурация; Namespace — изоляция и квоты; ServiceAccount, Role, RoleBinding, ClusterRole, ClusterRoleBinding — доступ.

Разделяй приложения по пространствам имён и задавай квоты:

```yaml
apiVersion: v1
kind: ResourceQuota
metadata:
  name: quota
  namespace: payments
spec:
  hard:
    requests.cpu: "4"
    requests.memory: 8Gi
    limits.cpu: "8"
    limits.memory: 16Gi
    pods: "40"
```

## Шаг 3. Повседневные команды kubectl

```sh
kubectl get pods,svc,deploy,ingress -n payments
kubectl get pods -A -o wide
kubectl describe pod <pod> -n payments
kubectl logs <pod> -n payments -c <container> --tail=200 -f
kubectl logs <pod> -n payments --previous
kubectl exec -it <pod> -n payments -- /bin/sh
kubectl port-forward svc/<service> 8080:80 -n payments
kubectl apply -f deploy.yaml
kubectl diff -f deploy.yaml
kubectl apply -f deploy.yaml --dry-run=server
kubectl rollout status deploy/<name> -n payments
kubectl rollout history deploy/<name> -n payments
kubectl rollout undo deploy/<name> -n payments --to-revision=2
kubectl rollout restart deploy/<name> -n payments
kubectl get events -n payments --sort-by=.lastTimestamp
kubectl events --types=Warning -n payments
kubectl explain deploy.spec.strategy
kubectl top pods -n payments
kubectl top nodes
```

Правила:
- `kubectl diff -f` показывает изменения до применения; на сервере с большими объектами он может быть тяжёлым, но это безопаснее слепого `apply`.
- `--dry-run=client -o yaml` генерирует заготовку без обращения к кластеру; `--dry-run=server` проверяет admission-контроллеры и валидацию API.
- `kubectl apply` ведёт учёт последней конфигурации в аннотации; не смешивай `apply` и императивные `kubectl edit`/`set` для одних объектов без необходимости.
- `kubectl delete` — необратимая операция; перед удалением проверяй пространство имён и селектор.
- Проверяй права через `kubectl auth can-i`:

```sh
kubectl auth can-i list pods -n payments
kubectl auth can-i --list -n payments
kubectl auth can-i get pods --subresource=log -n payments
kubectl auth can-i list pods --as=system:serviceaccount:payments:api -n payments
```

`--as` требует прав на impersonation; не выдавай их без нужды.

## Шаг 4. Манифесты

Минимальный корректный Deployment:

```yaml
apiVersion: apps/v1
kind: Deployment
metadata:
  name: api
  namespace: payments
  labels:
    app.kubernetes.io/name: api
spec:
  replicas: 3
  revisionHistoryLimit: 5
  strategy:
    type: RollingUpdate
    rollingUpdate:
      maxSurge: 1
      maxUnavailable: 0
  selector:
    matchLabels:
      app.kubernetes.io/name: api
  template:
    metadata:
      labels:
        app.kubernetes.io/name: api
    spec:
      securityContext:
        runAsNonRoot: true
        runAsUser: 10001
        runAsGroup: 10001
        fsGroup: 10001
        seccompProfile:
          type: RuntimeDefault
      containers:
        - name: api
          image: registry.example.com/api:1.4.2@sha256:<PIN-ME>
          imagePullPolicy: IfNotPresent
          ports:
            - name: http
              containerPort: 8080
          envFrom:
            - configMapRef:
                name: api-config
            - secretRef:
                name: api-secret
          resources:
            requests:
              cpu: 100m
              memory: 128Mi
            limits:
              cpu: 500m
              memory: 512Mi
          readinessProbe:
            httpGet:
              path: /health/ready
              port: http
            periodSeconds: 5
            timeoutSeconds: 2
            failureThreshold: 3
          livenessProbe:
            httpGet:
              path: /health/live
              port: http
            periodSeconds: 10
            timeoutSeconds: 2
            failureThreshold: 3
          startupProbe:
            httpGet:
              path: /health/live
              port: http
            periodSeconds: 2
            failureThreshold: 30
          securityContext:
            allowPrivilegeEscalation: false
            readOnlyRootFilesystem: true
            capabilities:
              drop: ["ALL"]
          volumeMounts:
            - name: tmp
              mountPath: /tmp
      volumes:
        - name: tmp
          emptyDir: {}
      terminationGracePeriodSeconds: 30
```

Требования к манифестам:
- **Метки и селекторы:** `spec.selector.matchLabels` должен совпадать с `spec.template.metadata.labels`; используй единые метки `app.kubernetes.io/name`, `app.kubernetes.io/instance`, `app.kubernetes.io/version`.
- **Requests и limits:** requests определяют планирование, limits — потолок. Для критичных сервисов задавай оба значения; учитывай классы QoS (`Guaranteed` при равенстве requests и limits, `Burstable`, `BestEffort`).
- **Пробы:** `readinessProbe` управляет трафиком, `livenessProbe` перезапускает зависший процесс, `startupProbe` даёт время на старт. Не ставь агрессивный `livenessProbe` без `startupProbe` для медленно стартующих приложений. Пробы должны обращаться к лёгким эндпоинтам, не зависящим от внешних сервисов.
- **securityContext:** `runAsNonRoot`, `allowPrivilegeEscalation: false`, `readOnlyRootFilesystem: true`, `capabilities.drop: ["ALL"]`, `seccompProfile: RuntimeDefault`. Не запускай контейнеры с `privileged: true` и не монтируй `hostPath` без крайней необходимости.
- **Образы:** фиксируй тег и дайджест, не используй `:latest` в продакшене; `imagePullSecrets` для приватных реестров.
- **Стратегия обновления:** `RollingUpdate` с `maxUnavailable: 0` для доступности, `Recreate` — когда две версии не могут работать одновременно.
- **PodDisruptionBudget:** защищает от одновременного вывода подов при `drain`:

```yaml
apiVersion: policy/v1
kind: PodDisruptionBudget
metadata:
  name: api
  namespace: payments
spec:
  minAvailable: 2
  selector:
    matchLabels:
      app.kubernetes.io/name: api
```

- **StatefulSet:** используй `serviceName` с headless-сервисом (`clusterIP: None`), `volumeClaimTemplates` для дисков, осознавай порядок запуска и обновления.
- **DaemonSet:** задавай `tolerations` для системных узлов только при необходимости; следи за `resources`, чтобы не переполнить узлы.
- **Job и CronJob:** ограничивай `backoffLimit`, `activeDeadlineSeconds`, `ttlSecondsAfterFinished`; для CronJob задавай `concurrencyPolicy: Forbid` или `Replace`, `startingDeadlineSeconds` и лимиты истории.
- **ConfigMap и Secret:** не храни секреты в ConfigMap и не коммить Secret с реальными значениями в Git. `Secret` в Kubernetes по умолчанию хранится в etcd в base64 (не шифрование); включай шифрование at rest, ограничивай RBAC на `get/list/watch secrets` и используй внешние хранилища секретов (Secrets Store CSI, External Secrets, Sealed Secrets). Монтируй секреты как файлы, если приложение умеет их перечитывать; `immutable: true` для неизменяемых конфигураций.

## Шаг 5. Helm и Kustomize

**Helm** — пакетный менеджер для шаблонов и релизов:

```sh
helm version
helm lint ./chart
helm template my-release ./chart -f values-prod.yaml
helm upgrade --install my-release ./chart -n payments -f values-prod.yaml --atomic --wait --timeout 5m
helm status my-release -n payments
helm history my-release -n payments
helm rollback my-release 2 -n payments
helm diff upgrade my-release ./chart -f values-prod.yaml   # плагин helm-diff
```

Правила: фиксируй версии зависимостей в `Chart.lock`, не подставляй секреты в `values.yaml` (используй внешние секреты или `--set` из защищённого хранилища), просматривай `helm template` перед применением, используй `--atomic` для отката при неудаче. Не храни релизные секреты в истории Helm без шифрования.

**Kustomize** встроен в kubectl:

```sh
kubectl kustomize overlays/prod
kubectl apply -k overlays/prod
kubectl diff -k overlays/prod
```

Структура: `base/` с общими ресурсами и `overlays/<env>/` с `kustomization.yaml`, патчами (`patches`, `patchesStrategicMerge` в старых версиях), `images`, `replicas`, `configMapGenerator`, `secretGenerator`. Не редактируй сгенерированные манифесты вручную; меняй источник.

## Шаг 6. Диагностика подов

Порядок разбора проблем:

```sh
kubectl get pods -n <ns> -o wide
kubectl describe pod <pod> -n <ns>
kubectl logs <pod> -n <ns> --all-containers --previous --tail=200
kubectl get events -n <ns> --sort-by=.lastTimestamp
kubectl get pod <pod> -n <ns> -o jsonpath='{.status.containerStatuses[*].state}'
```

Типовые состояния:

| Состояние | Причины | Что делать |
|---|---|---|
| `CrashLoopBackOff` | ошибка приложения, неверные переменные окружения, отсутствует файл/каталог, `OOMKilled` (код 137), команда не найдена (127), нет прав (126) | смотри `logs --previous`, `describe`, код возврата, лимиты памяти |
| `ImagePullBackOff` / `ErrImagePull` | неверное имя или тег образа, нет `imagePullSecrets`, недоступен реестр, истёк токен | проверь `image`, секрет реестра, доступность реестра с узла |
| `Pending` | не хватает ресурсов на узлах, невыполнимые `nodeSelector`/`affinity`, `taints`, не связан PVC | смотри события пода, `kubectl describe nodes`, квоты, StorageClass |
| `CreateContainerConfigError` | отсутствует ConfigMap или Secret, неверный ключ | проверь ссылки в `env`/`envFrom`/`volumes` |
| `Completed` | завершился Job или контейнер | нормально для Job, иначе проверь `restartPolicy` |
| `Evicted` | нехватка памяти или диска на узле | проверь `describe node`, `kubectl top`, лимиты и `ephemeral-storage` |

`kubectl top` требует установленного `metrics-server`; если команда недоступна, проверь его поды в `kube-system`. Для отладки без оболочки в образе используй `kubectl debug`:

```sh
kubectl debug -it <pod> -n <ns> --image=busybox:1.36 --target=<container>
kubectl debug node/<node> -it --image=busybox:1.36
```

## Шаг 7. Сеть

- **Service:** `ClusterIP` — внутренний виртуальный IP; `NodePort` — порт на каждом узле; `LoadBalancer` — внешний балансировщик через облако или MetalLB; `ExternalName` — CNAME. Headless (`clusterIP: None`) возвращает адреса подов напрямую.
- **Селекторы:** Service выбирает поды по меткам; проверь, что метки совпадают и `targetPort` соответствует порту контейнера. Диагностика: `kubectl get endpointslices -n <ns>`, `kubectl describe svc <svc>`.
- **Ingress:** маршрутизация HTTP(S) по хосту и пути; требует ingress-контроллер и `ingressClassName`. Проверь аннотации контроллера (TLS, rewrite, timeouts) по его документации. Для новых проектов рассматривай Gateway API, если он поддержан кластером.
- **NetworkPolicy:** по умолчанию поды не изолированы. Политика действует только при поддержке CNI. Начни с default-deny в пространстве имён и открывай нужные направления:

```yaml
apiVersion: networking.k8s.io/v1
kind: NetworkPolicy
metadata:
  name: default-deny
  namespace: payments
spec:
  podSelector: {}
  policyTypes: ["Ingress", "Egress"]
---
apiVersion: networking.k8s.io/v1
kind: NetworkPolicy
metadata:
  name: api-allow
  namespace: payments
spec:
  podSelector:
    matchLabels:
      app.kubernetes.io/name: api
  policyTypes: ["Ingress", "Egress"]
  ingress:
    - from:
        - podSelector:
            matchLabels:
              app.kubernetes.io/name: ingress
      ports:
        - protocol: TCP
          port: 8080
  egress:
    - to:
        - podSelector:
            matchLabels:
              app.kubernetes.io/name: db
      ports:
        - protocol: TCP
          port: 5432
    - to:
        - namespaceSelector: {}
      ports:
        - protocol: UDP
          port: 53
```

- **DNS:** имя сервиса внутри кластера — `<service>.<namespace>.svc.cluster.local`; короткое имя работает в пределах своего пространства имён. Проверяй CoreDNS (`kubectl -n kube-system get pods -l k8s-app=kube-dns`), `dnsPolicy` пода и `ndots` в `/etc/resolv.conf` внутри контейнера. Для отладки сети запусти временный под:

```sh
kubectl run netcheck -n <ns> --rm -it --restart=Never --image=nicolaka/netshoot -- \
  sh -c 'getent hosts api; nc -vz api 8080; curl -sv http://api:8080/health'
```

## Шаг 8. Хранение

- **PV и PVC:** `PersistentVolume` — ресурс кластера, `PersistentVolumeClaim` — запрос приложения. `StorageClass` определяет провижининг, `reclaimPolicy` (`Delete`/`Retain`), `volumeBindingMode` (`Immediate`/`WaitForFirstConsumer`) и `allowVolumeExpansion`.
- **Режимы доступа:** `ReadWriteOnce`, `ReadOnlyMany`, `ReadWriteMany`, `ReadWriteOncePod`; не все драйверы поддерживают все режимы.
- **StatefulSet:** `volumeClaimTemplates` создаёт отдельный PVC для каждой реплики.
- **Диагностика:** `kubectl get pvc -A`, `kubectl describe pvc <pvc>`, события провижинера, `kubectl get sc`. Для `Pending` проверь `storageClassName`, квоты, зону узла и `WaitForFirstConsumer`.
- **Безопасность:** не используй `hostPath` для данных приложений; проверяй права на тома и `fsGroup`; резервное копирование данных и конфигураций делай через профильные средства и учения из навыка `backup-restore-drill`.

## Шаг 9. Безопасность

1. **RBAC по принципу наименьших прав:** не выдавай `cluster-admin` пользователям и сервисам без необходимости; для приложений создавай отдельный `ServiceAccount` с `automountServiceAccountToken: false`, если токен не нужен, и минимальными Role/RoleBinding. Не давай `create` на `pods/exec` и `get` на `secrets` широкому кругу.
2. **Аудит прав:**

```sh
kubectl auth can-i --list --as=system:serviceaccount:<ns>:<sa> -n <ns>
kubectl get clusterrolebindings -o wide
kubectl get rolebindings -A
```

3. **Pod Security Admission:** маркируй пространства имён метками `pod-security.kubernetes.io/enforce: restricted` (или `baseline`), `audit` и `warn`. Уровни `privileged`, `baseline`, `restricted` описаны в [Pod Security Standards](https://kubernetes.io/docs/concepts/security/pod-security-standards/). Не отключай `restricted` в продакшене без обоснования.
4. **Секреты:** шифруй etcd at rest, ограничивай доступ к Secret, не логируй значения, используй внешний менеджер секретов; проверяй, что секреты не попали в Git и в образы.
5. **Образы:** используй минимальные базовые образы, фиксируй дайджесты, сканируй в CI (Trivy, Grype и аналоги), проверяй подписи (cosign) при наличии политики. Не запускай образы из непроверенных источников.
6. **Сеть:** default-deny NetworkPolicy, ограничивай egress, не публикуй административные порты и метрики наружу без аутентификации, проверяй TLS на входе и внутри кластера.
7. **Admission и политики:** для проверки манифестов в кластере используй OPA Gatekeeper, Kyverno или встроенные политики, если они приняты в организации; в CI — `kubeconform`, `kube-linter`, `conftest` и сканирование уязвимостей.
8. **Проверка конфигурации перед применением:** `kubectl diff`, `--dry-run=server`, просмотр `helm template`/`kubectl kustomize`. Не применяй манифесты из недоверенных источников без ревью.

## Шаг 10. Обновления и откаты

```sh
kubectl set image deploy/api api=registry.example.com/api:1.4.3 -n payments
kubectl annotate deploy/api kubernetes.io/change-cause="release 1.4.3" -n payments
kubectl rollout status deploy/api -n payments --timeout=5m
kubectl rollout history deploy/api -n payments
kubectl rollout undo deploy/api -n payments --to-revision=2
```

- Перед обновлением проверяй `readinessProbe`, `maxUnavailable`, PDB и достаточность ресурсов.
- Откат Deployment возвращает предыдущий ReplicaSet; `rollout undo` не отменяет миграции базы данных и побочные эффекты.
- Обновляй версию кластера по официальной документации: сначала control plane, затем узлы, с проверкой совместимости API, устаревших полей (плагин `kubectl-convert`, `pluto`), аддонов и CNI. Не обновляй несколько минорных версий за один шаг.
- Для узлов используй `kubectl cordon`, `kubectl drain <node> --ignore-daemonsets --delete-emptydir-data`, затем `kubectl uncordon` после возврата узла. `drain` учитывает PDB.

## Чек-лист перед сдачей

- [ ] Определены контекст, пространство имён, версии клиента и сервера.
- [ ] Манифесты проверены через `kubectl diff` и `--dry-run=server`, метки и селекторы совпадают.
- [ ] Заданы requests/limits, пробы, `securityContext`, `imagePullPolicy` и закреплённый образ.
- [ ] Есть PDB для критичных сервисов, стратегия обновления и план отката.
- [ ] RBAC минимален, секреты не хранятся в Git, Pod Security и NetworkPolicy настроены.
- [ ] После применения проверены `rollout status`, события, логи и доступность через `curl`/`port-forward`.
