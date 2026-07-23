# Deploy CorexStack CloudBeaver to Google Cloud Run

This folder deploys the **customized** build of this repo. Only the frontend
(`webapp/`) is customized, so the image overlays our web bundle on the official
`dbeaver/cloudbeaver` server image — no Java/Maven build required.

| File | Purpose |
|------|---------|
| `Dockerfile` | Multi-stage: Yarn-build webapp (with server GraphQL schemas) → overlay onto official image |
| `cloudbuild.yaml` | Cloud Build → Artifact Registry → Cloud Run |
| `deploy.ps1` | Windows helper for `gcloud builds submit` |
| `../../.gcloudignore` | Trims Cloud Build upload |

Targets the existing service shape:

- **Region:** `europe-southwest1`
- **Service:** `corexstack-cloudbeaver`
- **URL pattern:** `https://corexstack-cloudbeaver-….europe-southwest1.run.app/` (exact URL from `gcloud run services describe`)

---

## 0. Prerequisites (one-time)

```powershell
$env:PROJECT_ID = "your-gcp-project-id"
$env:REGION     = "europe-southwest1"
$env:REPO       = "corexstack"
$env:SERVICE    = "corexstack-cloudbeaver"

gcloud config set project $env:PROJECT_ID

gcloud services enable `
  run.googleapis.com `
  cloudbuild.googleapis.com `
  artifactregistry.googleapis.com

# Skip create if the repo already exists
gcloud artifacts repositories create $env:REPO `
  --repository-format=docker `
  --location=$env:REGION `
  --description="CorexStack images"
```

Grant Cloud Build permission to deploy Cloud Run:

```powershell
$PROJECT_NUMBER = gcloud projects describe $env:PROJECT_ID --format="value(projectNumber)"
$CB_SA = "$PROJECT_NUMBER@cloudbuild.gserviceaccount.com"

gcloud projects add-iam-policy-binding $env:PROJECT_ID `
  --member="serviceAccount:$CB_SA" --role="roles/run.admin"

gcloud projects add-iam-policy-binding $env:PROJECT_ID `
  --member="serviceAccount:$CB_SA" --role="roles/iam.serviceAccountUser"
```

> **Base image:** default `_CB_VERSION=26.1.3` (includes Connection Type APIs).
> Confirm the tag exists: https://hub.docker.com/r/dbeaver/cloudbeaver/tags

---

## 1. Build + deploy

From **`apps/cloudbeaver`** (this repo root):

```powershell
.\deploy\cloudrun\deploy.ps1 -ProjectId $env:PROJECT_ID
```

Or:

```powershell
gcloud builds submit `
  --config deploy/cloudrun/cloudbuild.yaml `
  --substitutions=_REGION=europe-southwest1,_SERVICE=corexstack-cloudbeaver,_REPO=corexstack,_CB_VERSION=26.1.3
```

This builds the image, pushes `:latest` + `:<build-id>`, and updates the
Cloud Run service. The service URL is printed at the end.

---

## Alternative: build locally, then deploy

Needs Docker Desktop (WSL recommended on Windows):

```powershell
$IMAGE = "$env:REGION-docker.pkg.dev/$env:PROJECT_ID/$env:REPO/$env:SERVICE`:latest"

# Build context is the repo root (needs webapp/ + server GraphQL schemas)
docker build -f deploy/cloudrun/Dockerfile --build-arg CB_VERSION=26.1.3 -t $IMAGE .

gcloud auth configure-docker "$env:REGION-docker.pkg.dev"
docker push $IMAGE

$PROJECT_NUMBER = gcloud projects describe $env:PROJECT_ID --format="value(projectNumber)"
$SERVICE_URL = "https://$env:SERVICE-$PROJECT_NUMBER.$env:REGION.run.app"

gcloud run deploy $env:SERVICE `
  --image $IMAGE `
  --region $env:REGION `
  --port 8080 `
  --allow-unauthenticated `
  --execution-environment gen2 `
  --cpu 2 --memory 2Gi --cpu-boost `
  --min-instances 1 --max-instances 1 `
  --timeout 3600 `
  --set-env-vars "CLOUDBEAVER_WEB_SERVER_PORT=8080,CB_SERVER_NAME=CoreXStack CloudBeaver,CB_SERVER_URL=$SERVICE_URL/"
```

---

## Why these Cloud Run settings

- **`--port 8080` + `CLOUDBEAVER_WEB_SERVER_PORT=8080`** — CloudBeaver defaults to 8978; Cloud Run expects 8080.
- **`--memory 2Gi --cpu 2 --cpu-boost`** — JVM headroom + faster cold start.
- **`--min-instances 1`** — avoids ~30–60s cold starts (set `0` to save cost).
- **`--max-instances 1`** — embedded **H2** is local to one instance; do not scale out without an external DB.
- **`--timeout 3600`** — long-lived GraphQL / websocket traffic.

---

## Data persistence (important)

Cloud Run disks are **ephemeral**. With default H2, users/connections/scripts
reset on every new revision. For real use:

### Option A — Cloud SQL (PostgreSQL) metadata

```text
--set-env-vars CLOUDBEAVER_DB_DRIVER=postgres-jdbc,CLOUDBEAVER_DB_URL=jdbc:postgresql://HOST:5432/cloudbeaver,CLOUDBEAVER_DB_USER=...,CLOUDBEAVER_DB_PASSWORD=...
--add-cloudsql-instances PROJECT:REGION:INSTANCE
```

Then you can raise `--max-instances` (add `--session-affinity`).

### Option B — GCS workspace mount (gen2)

```text
--add-volume=name=ws,type=cloud-storage,bucket=YOUR_BUCKET
--add-volume-mount=volume=ws,mount-path=/opt/cloudbeaver/workspace
```

Keep `--max-instances 1` with Option B.

---

## Local Vite against this deployment

After deploy, point the frontend proxy at the Cloud Run URL (already the default
in `webapp/packages/product-default/vite.config.ts`):

```powershell
$env:server = "https://corexstack-cloudbeaver-….run.app/"   # use the URL printed after deploy
yarn workspace @cloudbeaver/product-default dev
```

---

## Updating after code changes

Re-run `.\deploy\cloudrun\deploy.ps1`. Each run publishes a new image and rolls
out a new Cloud Run revision.
