# Deploy CorexStack CloudBeaver to Google Cloud Run via Cloud Build.
#
# Usage (from apps/cloudbeaver):
#   .\deploy\cloudrun\deploy.ps1
#   .\deploy\cloudrun\deploy.ps1 -ProjectId my-gcp-project -CbVersion 26.1.3
#
# Prerequisites: gcloud CLI authenticated (`gcloud auth login`) and
# one-time GCP setup from README.md.

[CmdletBinding()]
param(
  [string] $ProjectId = $env:PROJECT_ID,
  [string] $Region = $(if ($env:REGION) { $env:REGION } else { 'europe-southwest1' }),
  [string] $Repo = $(if ($env:REPO) { $env:REPO } else { 'corexstack' }),
  [string] $Service = $(if ($env:SERVICE) { $env:SERVICE } else { 'corexstack-cloudbeaver' }),
  [string] $CbVersion = $(if ($env:CB_VERSION) { $env:CB_VERSION } else { '26.1.3' }),
  [string] $CbServerName = $(if ($env:CB_SERVER_NAME) { $env:CB_SERVER_NAME } else { 'CoreXStack CloudBeaver' })
)

$ErrorActionPreference = 'Stop'

$repoRoot = Resolve-Path (Join-Path $PSScriptRoot '..\..')
Set-Location $repoRoot

if (-not $ProjectId) {
  $ProjectId = (gcloud config get-value project 2>$null).Trim()
}
if (-not $ProjectId -or $ProjectId -eq '(unset)') {
  throw 'Set -ProjectId or run: gcloud config set project YOUR_PROJECT_ID'
}

Write-Host "Project : $ProjectId"
Write-Host "Region  : $Region"
Write-Host "Service : $Service"
Write-Host "Image   : $Region-docker.pkg.dev/$ProjectId/$Repo/$Service"
Write-Host "CB base : dbeaver/cloudbeaver:$CbVersion"
Write-Host ""

gcloud config set project $ProjectId | Out-Null

$substitutions = @(
  "_REGION=$Region",
  "_SERVICE=$Service",
  "_REPO=$Repo",
  "_CB_VERSION=$CbVersion",
  "_CB_SERVER_NAME=$CbServerName"
) -join ','

gcloud builds submit `
  --config deploy/cloudrun/cloudbuild.yaml `
  --substitutions $substitutions

if ($LASTEXITCODE -ne 0) {
  throw "Cloud Build failed with exit code $LASTEXITCODE. See logs above."
}

Write-Host ""
Write-Host "Done. Service URL:"
gcloud run services describe $Service --region $Region --format='value(status.url)'
