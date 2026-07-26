# Deploy CorexStack CloudBeaver to Google Cloud Run

This repo overlays a customized CloudBeaver **webapp** on the official
`dbeaver/cloudbeaver` server image and deploys to Cloud Run.

| File | Purpose |
|------|---------|
| [`Dockerfile`](../../Dockerfile) | **Canonical** multi-stage image (repo root) |
| [`cloudbuild.yaml`](../../cloudbuild.yaml) | **Canonical** Cloud Build → Cloud Run (repo root; use for GitHub triggers) |
| `deploy.ps1` | Windows helper for `gcloud builds submit` |
| [`../../.gcloudignore`](../../.gcloudignore) | Trims Cloud Build upload |

Targets:

- **Region:** `europe-southwest1`
- **Service:** `corexstack-cloudbeaver`
- **Artifact Registry:** `corexstack`

---

## GitHub → Cloud Build trigger (recommended)

1. Connect the **cloudbeaver** GitHub repo to Cloud Build.
2. Create a trigger:
   - **Event:** Push to your main branch
   - **Source:** cloudbeaver repo
   - **Configuration:** Cloud Build configuration file
   - **Cloud Build configuration file location:** `cloudbuild.yaml`
   - **Substitution variables** (optional):

| Variable | Default | Notes |
|----------|---------|--------|
| `_REGION` | `europe-southwest1` | |
| `_SERVICE` | `corexstack-cloudbeaver` | |
| `_REPO` | `corexstack` | Artifact Registry repo |
| `_CB_VERSION` | `26.1.3` | Base `dbeaver/cloudbeaver` tag |
| `_CB_SERVER_NAME` | `CoreXStack CloudBeaver` | |

3. One-time GCP (same as frontend/backend):
   - Artifact Registry repo `corexstack` in `europe-southwest1`
   - APIs: `run`, `cloudbuild`, `artifactregistry`
   - Cloud Build SA: `roles/run.admin` + `roles/iam.serviceAccountUser`

After deploy, point:

- Frontend trigger `_CLOUDBEAVER_URL` → CloudBeaver service URL  
- Backend `_CLOUDBEAVER_GQL_URL` → `{url}/api/gql`  
- Backend `_CB_SERVER_URL` → `{url}/`

---

## Manual submit

From **`apps/cloudbeaver`** (repo root):

```powershell
# Defaults in cloudbuild.yaml are enough:
gcloud builds submit --config=cloudbuild.yaml

# Or with explicit substitutions (PowerShell: keep quotes around the value):
gcloud builds submit --config=cloudbuild.yaml `
  --substitutions="_CB_VERSION=26.1.3,SHORT_SHA=$(git rev-parse --short HEAD)"
```

Helper script:

```powershell
.\deploy\cloudrun\deploy.ps1 -ProjectId corexstack
```

---

## Why these Cloud Run settings

- **`--port 8080` + `CLOUDBEAVER_WEB_SERVER_PORT=8080`** — CloudBeaver defaults to 8978; Cloud Run expects 8080.
- **`CLOUDBEAVER_BIND_SESSION_TO_IP=false`** — required behind Cloud Run / reverse proxies so session cookies work across IPs.
- **`--memory 2Gi --cpu 2 --cpu-boost`** — JVM headroom + faster cold start.
- **`--min-instances 1`** — avoids long cold starts (set `0` to save cost).
- **`--max-instances 1`** — embedded **H2** is local to one instance; do not scale out without an external DB.
- **`--timeout 3600`** — long-lived GraphQL / websocket traffic.
