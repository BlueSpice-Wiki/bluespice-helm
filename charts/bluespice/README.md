# BlueSpice Helm Chart

<img style="display:block;margin:auto" src="https://bluespice.com/wp-content/uploads/2022/09/bluespice_logo.png" alt="BlueSpice MediaWiki logo" />

Helm chart for containerized deployment of [BlueSpice Wiki](https://bluespice.com) on Kubernetes.

## Table of Contents

- [Prerequisites](#prerequisites)
- [Installation](#installation)
- [Platform-Specific Notes](#platform-specific-notes)
- [Configuration](#configuration)
- [Local Development](#local-development)
- [Upgrade](#upgrade)
- [Further Documentation](#further-documentation)

## Prerequisites

- Kubernetes 1.25+
- Helm 3.10+
- A StorageClass that supports `ReadWriteMany` (RWX) for the wiki PVC — or use `wikiServicesCombineWebAndTask: true` with `ReadWriteOnce` (see [Local Development](#local-development))

## Installation

> [!WARNING]
> Depending on your Kubernetes platform and storage/network stack, additional adjustments may be required.
> Check [Platform-Specific Notes](#platform-specific-notes) before installing.

> [!NOTE]
> `values-local.yaml` is the local template for Minikube. It keeps the non-sensitive defaults, but you still need to replace the password placeholders before install or override them with `--set`.

```bash
# 1. Create namespace
kubectl create namespace bluespice

# 2. Create secrets
kubectl -n bluespice create secret generic internal-wiki-secrets \
  --from-literal=CHAT_AI_CHAT_SERVICE_API_KEY=$(openssl rand -base64 128 | tr -d '/+=\n' | head -c 64) \
  --from-literal=INTERNAL_CHAT_TOKEN=$(openssl rand -base64 128 | tr -d '/+=\n' | head -c 64) \
  --from-literal=INTERNAL_CHAT_WIKI_ACCESS_TOKEN=$(openssl rand -base64 128 | tr -d '/+=\n' | head -c 64) \
  --from-literal=INTERNAL_SIMPLESAMLPHP_ADMIN_PASS=$(openssl rand -base64 64 | tr -d '/+=\n' | head -c 16) \
  --from-literal=INTERNAL_SIMPLESAMLPHP_SECRET_SALT=$(openssl rand -base64 128 | tr -d '/+=\n' | head -c 64) \
  --from-literal=INTERNAL_WIKI_UPGRADEKEY=$(openssl rand -base64 64 | tr -d '/+=\n' | head -c 16) \
  --from-literal=INTERNAL_WIKI_SECRETKEY=$(openssl rand -base64 128 | tr -d '/+=\n' | head -c 64) \
  --from-literal=INTERNAL_WIKI_TOKEN_AUTH_SALT=$(openssl rand -base64 128 | tr -d '/+=\n' | head -c 64) \
  --from-literal=INTERNAL_WIRE_API_KEY=$(openssl rand -base64 128 | tr -d '/+=\n' | head -c 64)

# 3. Install
helm install bluespice . -n bluespice -f values-local.yaml

# 4. Wait for the wiki to start (~3-5 min on first install)
kubectl wait --for=condition=Ready pod -l 'app in (wiki-web,wiki-task)' -n bluespice --timeout=600s

# 5. Access the wiki
kubectl port-forward -n bluespice svc/wiki-web 8080:80
# → http://localhost:8080
```

> [!NOTE]
> Wait a few seconds after the port-forward starts before opening the URL. PHP-FPM inside the pod may still be initializing and will return HTTP 503 briefly.

Database initialisation runs automatically in the `wiki-task` container (`start-installer && start-task --runAll`) and sets up the database schema on first install. When `wikiServicesCombineWebAndTask` is enabled, the installer runs in the `wiki-task` container of the combined pod.

### Local secrets for minikube

Replace the placeholders in `values-local.yaml` before install:

- `wikiEnv.configEnv.WIKI_INITIAL_ADMIN_PASS`
- `statefulBackendServices.database.secrets.MARIADB_ROOT_PASSWORD`
- `statefulBackendServices.database.secrets.MARIADB_PASSWORD`

> [!IMPORTANT]
> All three passwords must be **at least 10 characters** long. MediaWiki enforces this for the admin password, and using shorter values causes the installer to silently skip database setup — it will still report success, but the wiki will be non-functional.

The file already includes the other Minikube-local defaults such as `global.image.*`, `wikiEnv.configEnv.EDITION`, `wikiServicesCombineWebAndTask`, `wikiEnv.extraEnvFrom`, and the `wire` env wiring.

Or keep `values-local.yaml` unchanged and override the placeholders at install time with `--set-string`:

```bash
helm install bluespice . -n bluespice \
  -f values-local.yaml \
  --set-string wikiEnv.configEnv.WIKI_INITIAL_ADMIN_PASS='your-admin-password' \
  --set-string statefulBackendServices.database.secrets.MARIADB_ROOT_PASSWORD='your-root-password' \
  --set-string statefulBackendServices.database.secrets.MARIADB_PASSWORD='your-wiki-password'
```

For the initial login, use the admin user from `wikiEnv.configEnv.WIKI_INITIAL_ADMIN_USER`.
By default that is `Admin`. The password is either the value you set in `WIKI_INITIAL_ADMIN_PASS` or the generated one stored at `/data/initialAdminPassword` after install:

```bash
kubectl exec -n bluespice deployment/wiki-web -c wiki-web -- cat /data/initialAdminPassword
```

When you access the wiki through `kubectl port-forward`, keep `WIKI_HOST` on `localhost` and `WIKI_PORT` on `8080` in `values-local.yaml`. A hostname like `wiki.local` or a mismatching public port will make the login redirect point to an unreachable URL on your machine.

## Platform-Specific Notes

The following sections are based on the stack we tested in Minikube. Other platforms are marked as untested and may need additional adjustment.

### Minikube

- Use `values-local.yaml`.
- Minikube usually provides `ReadWriteOnce` only, while the chart default for `wiki-pvc` is `ReadWriteMany`.
- Keep `wikiServicesCombineWebAndTask: true` for local RWO storage.

### kind (untested)

- `kind` local-path storage is typically `ReadWriteOnce`.
- Use the same approach as minikube (`wikiServicesCombineWebAndTask: true`, `ReadWriteOnce`).
- Set `wikiServicesVolume.wiki-pvc.storageClassName` to your actual class (often `standard` or `local-path`).

### Managed Kubernetes (EKS/GKE/AKS) (untested)

- Verify whether your StorageClass supports `ReadWriteMany`.
- If RWX is unavailable, switch to RWO + `wikiServicesCombineWebAndTask: true`.
- Review ingress class and annotations (`ingress.ingressClassName`, `ingress.ingressAnnotations`) for your controller.

### OpenShift (untested)

- Review pod security settings (`global.podSecurityContext`, `global.containerSecurityContext`).
- You may need to set `fsGroup` depending on your SCC and storage setup.

## Configuration

All values can be overridden by passing `-f your-values.yaml` to `helm install`/`helm upgrade`.  
**Never commit passwords to version control.** Pass secrets via a separate values file excluded from git, or via `--set`.

### Required — must be set before install

| Value | Description |
|---|---|
| `statefulBackendServices.database.secrets.MARIADB_ROOT_PASSWORD` | MariaDB root password |
| `statefulBackendServices.database.secrets.MARIADB_PASSWORD` | MariaDB password for the wiki user |

### Wiki

| Value | Default | Description |
|---|---|---|
| `wikiEnv.configEnv.WIKI_NAME` | `BlueSpice` | Name of the wiki |
| `wikiEnv.configEnv.WIKI_LANG` | `en` | Wiki language |
| `wikiEnv.configEnv.WIKI_HOST` | `localhost` | Public hostname (used in URLs and emails) |
| `wikiEnv.configEnv.WIKI_PORT` | `80` | Public port |
| `wikiEnv.configEnv.WIKI_PROTOCOL` | `http` | `http` or `https` |
| `wikiEnv.configEnv.EDITION` | `free` | `free` (Docker Hub) or `pro` (private registry) |
| `wikiEnv.configEnv.WIKI_INITIAL_ADMIN_USER` | `Admin` | Username of the initial admin account |
| `wikiEnv.configEnv.WIKI_INITIAL_ADMIN_PASS` | _(empty = auto-generate)_ | Initial admin password — read from `/data/initialAdminPassword` after install |

Read the generated admin password after install:
```bash
kubectl exec -n bluespice deployment/wiki-web -c wiki-web -- cat /data/initialAdminPassword
```

### Images

| Value | Default | Description |
|---|---|---|
| `global.image.repository` | `bluespice` | Registry/org for the wiki image (`bluespice/wiki`) |
| `global.image.backendrepo` | `bluespice` | Registry/org for backend images (diagram, pdf, …) |
| `global.image.wikiTag` | `5.2` | Wiki image tag |
| `global.image.backendTag` | `5.2` | Backend image tag |
| `global.imagePullPolicy` | `IfNotPresent` | Image pull policy |
| `global.regcred` | _(empty)_ | Base64-encoded Docker config JSON for private registry pull secret |

### Storage

| Value | Default | Description |
|---|---|---|
| `wikiServicesVolume.wiki-pvc.storageClassName` | _(cluster default)_ | StorageClass for the wiki PVC |
| `wikiServicesVolume.wiki-pvc.accessModes` | `["ReadWriteMany"]` | Use `["ReadWriteOnce"]` together with `wikiServicesCombineWebAndTask: true` if RWX is unavailable |
| `wikiServicesVolume.wiki-pvc.resources.requests.storage` | `5Gi` | Wiki PVC size |
| `wikiServicesVolume.wiki-pvc.annotations` | `{}` | Extra annotations for the wiki PVC |
| `statefulBackendServices.<name>.volumes[].annotations` | `{}` | Extra annotations for stateful backend PVCs |
| `wikiServicesCombineWebAndTask` | `false` | Run wiki-web and wiki-task in the same pod (required when using RWO storage) |

### Database

| Value | Default | Description |
|---|---|---|
| `wikiEnv.configEnv.DB_HOST` | `database` | Database hostname |
| `wikiEnv.configEnv.DB_USER` | `bluespice` | Database user |
| `wikiEnv.configEnv.DB_NAME` | `bluespice` | Database name |
| `statefulBackendServices.database.enabled` | `true` | Deploy the bundled MariaDB — set to `false` to use an external database |
| `statefulBackendServices.database.secrets.MARIADB_ROOT_PASSWORD` | _(empty)_ | **Required** — MariaDB root password |
| `statefulBackendServices.database.secrets.MARIADB_PASSWORD` | _(empty)_ | **Required** — MariaDB wiki user password |

To use an **external database**, set `statefulBackendServices.database.enabled: false` and provide `wikiEnv.secretEnv.DB_PASS`.

### Search (OpenSearch)

Disabled by default. Enable to get full-text search:

```yaml
statefulBackendServices.search:
  enabled: true
wikiEnv:
  configEnv:
    SEARCH_HOST: search
    SEARCH_PORT: "9200"
    SEARCH_PROTOCOL: http
```

### Frontend cache

Disabled by default. Enable it to place a Varnish cache in front of `wiki-web`:

```yaml
frontendcache:
  enabled: true
  # backendHost: wiki-web
  # backendPort: 80
```

When enabled, Ingress path `/` targets the `frontendcache` Service instead of `ingress.name`, and the cache forwards to `wiki-web:80` (the wiki Service forwards to container port `9090`). The chart sets `VARNISH_HTTP_PORT` to `frontendcache.targetPort` so Varnish listens on the Service target port. The image follows the backend convention: `<global.image.backendrepo>/frontendcache:<global.image.backendTag>`.

### AI services

Disabled by default. `ai.enabled: true` deploys three services, the same as `CHAT=true` + `AI=true` in [bluespice-deploy](https://github.com/hallowelt/bluespice-deploy):

| Service | Image | Purpose |
|---|---|---|
| `chat` | `<global.image.backendrepo>/chat:<global.image.backendTag>` | Chat bridge for the wiki ChatBot (Ingress `/_chat`), optional Slack, MS Teams and Rocket.Chat connectors |
| `ai` | `<global.image.backendrepo>/ai:<global.image.backendTag>` | Answers chat questions with an LLM, based on the pages the wiki exports |
| `ai-database` | `neo4j:5.26` | Vector and graph store of the `ai` service |

**Pro edition only.** The wiki side of the chat (extensions ChatBot and ChatIntegration) is part of the pro edition (`wikiEnv.configEnv.EDITION: pro`, images from the private registry). With the free images the AI services start, but the wiki has no chat.

Each of them can be turned off on its own, e.g. chat without AI:

```yaml
ai:
  enabled: true
statelessbackendServices:
  ai:
    enabled: false
statefulBackendServices:
  aiDatabase:
    enabled: false
```

**Secrets.** The chat and AI tokens are read from `internal-wiki-secrets` (`INTERNAL_CHAT_TOKEN`, `INTERNAL_CHAT_WIKI_ACCESS_TOKEN`, `CHAT_AI_CHAT_SERVICE_API_KEY`, see [Installation](#installation)). If your Secret was created without them, add them before enabling AI, otherwise the `chat` and `ai` pods do not start (`CreateContainerConfigError`); the wiki is not affected.

**Minimal configuration:**

```yaml
ai:
  enabled: true
  serviceTokenCidr: 10.42.0.0/16        # your cluster pod CIDR
statelessbackendServices:
  ai:
    configEnv:
      AI__LLM_PROVIDER: openai          # azure, google, ionos, ollama or openai
    secretEnv:
      AI__OPENAI__API_KEY: ""           # supply via --set-string, or use existingSecret
statefulBackendServices:
  aiDatabase:
    secrets:
      NEO4J_PASSWORD: ""                # at least 8 characters, or use existingSecret
ingress:
  chatAnnotations:
    haproxy.org/path-rewrite: '/_(chat|msteams)/?(.*) /\2'
```

See the [bluespice/ai](https://github.com/BlueSpice-Wiki/docker-bluespice-ai) and [bluespice/chat](https://github.com/BlueSpice-Wiki/docker-bluespice-chat) image documentation for all variables. Set them in `configEnv`, or in `secretEnv` for API keys and messenger credentials.

**Versions.** Use the `ai` and `chat` images 5.2.7 or later (`global.image.backendTag`); earlier 5.2 images ship an older AI service.

**Azure OpenAI.** Set `AI__AZURE__OPENAI_ENDPOINT` to the resource URL, e.g. `https://<resource>.openai.azure.com/`; the `ai` service appends `/openai/v1` itself. Embeddings use the same endpoint and key unless `AI__AZURE__EMBEDDING__ENDPOINT` / `AI__AZURE__EMBEDDING__API_KEY` are set for a separate resource. Put the API key into `secretEnv` (`AI__AZURE__OPENAI_API_KEY`) or into your `existingSecret`; the key names of that Secret are used as variable names.

**Wiki content.** The wiki queues changed pages and exports them for the AI once a night (01:00). Until the first export, chat has no wiki content and `ai` logs `Wiki ID '…' does not point to any organisation`. To export right away:

```bash
kubectl exec -n bluespice deployment/wiki-task -c wiki-task -- \
  /app/bin/run-maintenance /app/bluespice/w/extensions/WikiRAG/maintenance/exportQueued.php
```

(With `wikiServicesCombineWebAndTask: true` use `deployment/wiki-web -c wiki-task`.)

**Changing secrets.** `chat`, `ai` and the wiki read their secrets at startup: restart them after changing a Secret (`kubectl rollout restart deploy/ai`). Neo4j applies `NEO4J_PASSWORD` only when it creates its database; to change it later, change the password in Neo4j as well (or delete `ai-database-pvc` to rebuild the AI index).

**MS Teams.** The connector behind `/_msteams` (port 8090) only starts when the `CHAT_MSTEAMS_BOT_*` variables are set; until then the route answers `503`.

| Value | Default | Description |
|---|---|---|
| `ai.serviceTokenCidr` | _(empty)_ | Pod CIDR the wiki accepts the chat service token from. Empty = the wiki pod's own /24 only, which makes chat fail with `403 rest-read-denied` on multi-node clusters |
| `statelessbackendServices.ai.configEnv.AI__LLM_PROVIDER` | _(empty)_ | LLM provider (required) |
| `statelessbackendServices.ai.configEnv.AI__ENVIRONMENT` | `production` | `mock` returns dummy answers without an LLM (testing) |
| `statelessbackendServices.ai.secretEnv` | `{}` | Provider API keys, e.g. `AI__OPENAI__API_KEY` |
| `statelessbackendServices.ai.existingSecret.name` | _(empty)_ | Use an existing Secret for the provider API keys |
| `statelessbackendServices.ai.colocateWithWiki` | `auto` | Schedule `ai` on the wiki's node: `auto` (when `wikiServicesCombineWebAndTask` is set), `true` or `false` |
| `statelessbackendServices.chat.secretEnv` | `{}` | Messenger credentials, e.g. `CHAT_SLACK_BOT_TOKEN` |
| `statelessbackendServices.chat.msteams.enabled` | `false` | Expose the MS Teams connector at `/_msteams` |
| `statelessbackendServices.chat.ingressPath` | `/_chat` | Path of the chat Ingress (regex for ingress-nginx, see below) |
| `statefulBackendServices.aiDatabase.secrets.NEO4J_PASSWORD` | _(empty)_ | Neo4j password, required unless `existingSecret.name` is set |
| `statefulBackendServices.aiDatabase.volumes[0].resources.requests.storage` | `5Gi` | Size of the Neo4j volume |

**Chat Ingress.** The chat service expects the `/_chat` (and `/_msteams`) prefix to be removed. Set the rewrite of your ingress controller in `ingress.chatAnnotations`:

| Controller | Configuration |
|---|---|
| HAProxy Ingress | `haproxy.org/path-rewrite: '/_(chat\|msteams)/?(.*) /\2'` |
| OpenShift Router | `haproxy.router.openshift.io/rewrite-target: /` |
| Traefik | a `StripPrefix` Middleware for `/_chat` and `/_msteams` (e.g. via `extraDeploy`) and `traefik.ingress.kubernetes.io/router.middlewares: <namespace>-<middleware>@kubernetescrd` |
| ingress-nginx | `nginx.ingress.kubernetes.io/rewrite-target: /$2` and `nginx.ingress.kubernetes.io/use-regex: "true"`, with `statelessbackendServices.chat.ingressPath: /_chat(/\|$)(.*)` and `ingressPathType: ImplementationSpecific` |

**Wiki volume.** The wiki exports pages for the AI (WikiRAG) to `bluespice/rag` on `wiki-pvc`, and `ai` mounts that directory at `/watch`:

- **ReadWriteMany** (default): `ai` runs as its own pod on any node.
- **ReadWriteOnce** (`wikiServicesCombineWebAndTask: true`): `ai` is scheduled on the node of the wiki pod (`colocateWithWiki: auto`), since the volume can only be attached to one node. If that node has no capacity left, `ai` stays `Pending`; the wiki is not affected.
  The wiki pod and `ai` then stop before their successor starts (`maxSurge: 0`, `maxUnavailable: 1`), and the wiki pod prefers the node where `ai` runs, so a restarted wiki pod does not land on another node while `ai` still holds the volume. If that node is full, the new wiki pod is placed elsewhere and waits with a `Multi-Attach error` until `ai` is restarted (`kubectl rollout restart deploy/ai`). To avoid this completely, pin both pods to one node with `nodeSelector` (`wikiServices.wiki-web.nodeSelector` and `statelessbackendServices.ai.nodeSelector`). Your own `strategy` or `affinity` on `wiki-web` replaces these defaults.
- **ReadWriteOncePod** volumes cannot be shared and are not supported for AI.

**Sizing.** Keep `replicas: 1` for `chat` and `ai`. Neo4j needs about 1–4 GiB memory depending on the wiki size; set `statefulBackendServices.aiDatabase.resources` and the heap/page-cache variables (examples in `values.yaml`). The Neo4j container downloads the APOC plugin at startup (`NEO4J_PLUGINS`), so it needs internet access or a custom image.

The Neo4j volume is kept when AI is turned off (`helm.sh/resource-policy: keep`) and reused when it is turned on again. Delete `ai-database-pvc` manually to drop the AI index.

### Optional Services

| Value | Default | Description |
|---|---|---|
| `ai.enabled` | `false` | Deploy the AI services (chat, ai, ai-database), see [AI services](#ai-services) |
| `frontendcache.enabled` | `false` | Deploy the optional frontend cache and route Ingress `/` through it |
| `statefulBackendServices.search.enabled` | `false` | Enable bundled OpenSearch |

### Ingress

| Value | Default | Description |
|---|---|---|
| `ingress.tls` | `true` | Enable TLS on the Ingress |
| `ingress.tlsSecret` | `wiki-ingress-cert` | TLS Secret name |
| `ingress.ingressClassName` | _(empty)_ | Ingress class |
| `ingress.ingressAnnotations` | `{}` | Additional Ingress annotations |
| `ingress.chatAnnotations` | `{}` | Annotations for the `/_chat` Ingress, merged over `ingressAnnotations` (path rewrite, see [AI services](#ai-services)) |

## Local Development

For local development, use the [Minikube notes](#minikube) in [Platform-Specific Notes](#platform-specific-notes) together with `values-local.yaml`.

## Upgrade

```bash
helm upgrade bluespice . -n bluespice -f values-local.yaml
```

**From 1.1.x to 1.2.0:** with `ai.enabled: false` (default) the upgrade restarts no pod; it changes no existing resource except the update strategy of `wiki-web` with `wikiServicesCombineWebAndTask: true` (see below). If you had set `ai.enabled: true` in 1.1.x (where it had no effect besides the wiki's chat setting), 1.2.0 deploys the AI services and the upgrade stops before changing anything until `statefulBackendServices.aiDatabase.secrets.NEO4J_PASSWORD` is set. Enabling AI on an existing installation restarts `wiki-web` and `wiki-task` once, because their chat settings change. With `wikiServicesCombineWebAndTask: true` (ReadWriteOnce `wiki-pvc`), 1.2.0 sets `maxSurge: 0` / `maxUnavailable: 1` on `wiki-web`: the old wiki pod is stopped before the new one starts, so a new pod on another node no longer waits forever for the volume held by the old one. Wiki updates in this mode now have a short downtime. The setting is applied without restarting the pod; `wikiServices.wiki-web.strategy` overrides it. Do not set `strategy: {type: Recreate}` on an existing wiki Deployment: Kubernetes rejects switching the type of an existing Deployment (`spec.strategy.rollingUpdate: Forbidden`); use `type: RollingUpdate` with `maxSurge: 0` and `maxUnavailable: 1` instead.

**`--reuse-values`:** this option keeps the values of the installed release and ignores the defaults of the new chart, so the entries added in 1.2.0 (`chat`, `ai`, `aiDatabase`) are missing and `ai.enabled: true` deploys nothing. Upgrade with your values files (`-f`) or with `--reset-then-reuse-values` (Helm ≥ 3.14).

**Manual changes and Helm 4:** Helm 4 applies resources server-side and refuses to overwrite fields that were changed with `kubectl patch`/`edit` (`Apply failed with 1 conflict`). Run the upgrade with `--force-conflicts` to let the chart take these fields back.

To run database updates manually after an upgrade:
```bash
kubectl exec -n bluespice deployment/wiki-web -c wiki-web -- /app/bin/run-updates
```

## Further Documentation

- [BlueSpice Installation Guide (Docker)](https://en.wiki5.bluespice.com/wiki/Setup:Installation_Guide/Docker)
- [BlueSpice Wiki image documentation](https://github.com/hallowelt/docker-bluespice-wiki/blob/main/README.md)
- [Support & contact](https://bluespice.com/contact/)
- [Community forums](https://community.bluespice.com/)
