# syntax=docker/dockerfile:1

# ---------------------------------------------------------------------------
# CorexStack CloudBeaver — Cloud Run image
#
# Only the frontend (webapp) is customized in this repo, so we:
#   1. build the custom web bundle with Node/Yarn
#   2. overlay it on top of the official CloudBeaver server image
#
# This avoids the heavy Java/Maven backend build entirely.
#
# Build context MUST be the repo root (apps/cloudbeaver), e.g.:
#   docker build -t IMAGE .
#   gcloud builds submit --config=cloudbuild.yaml
#
# Cloud Build / GitHub trigger: set config path to cloudbuild.yaml and
# included files / working directory to this repo root.
# ---------------------------------------------------------------------------

# Base server image. Prefer a tag that matches (or is newer than) the
# frontend GraphQL surface. 26.1.3+ includes ConnectionType APIs used by
# the branding frontend. Confirm tags at:
#   https://hub.docker.com/r/dbeaver/cloudbeaver/tags
ARG CB_VERSION=26.1.3

# ----------------------------- Stage 1: web build --------------------------
FROM node:22-bookworm AS webbuild

ENV NODE_OPTIONS=--max-old-space-size=6144

# Layout must match local monorepo paths used by GraphQL codegen:
#   webapp/packages/core-sdk/codegen.ts → ../../../server/bundles/*/schema/**/*.graphqls
WORKDIR /build/webapp
COPY webapp/ ./
COPY server/bundles/ /build/server/bundles/

# Pin the exact Yarn version declared in package.json "packageManager"
RUN corepack enable && corepack prepare yarn@4.14.1 --activate

# Install deps (Yarn PnP) and produce the production bundle.
# Output lands in packages/product-default/lib
#
# Do not use --immutable here: the workspace vendors react-data-grid via
# file:./artifacts, and Cloud Build's upload filters can change that folder's
# content hash vs the developer machine lockfile. A normal install refreshes
# only that resolution and still installs from yarn.lock for everything else.
RUN yarn install
RUN yarn workspace @cloudbeaver/product-default run bundle

# ----------------------------- Stage 2: runtime ---------------------------
ARG CB_VERSION
FROM dbeaver/cloudbeaver:${CB_VERSION}

# Replace the stock static frontend with our customized bundle
RUN rm -rf /opt/cloudbeaver/web/*
COPY --from=webbuild /build/webapp/packages/product-default/lib/ /opt/cloudbeaver/web/
RUN find /opt/cloudbeaver/web -type d -exec chmod 755 {} \; && \
    find /opt/cloudbeaver/web -type f -exec chmod 644 {} \;

# Cloud Run sends traffic to the container port below; make CloudBeaver listen there.
ENV CLOUDBEAVER_WEB_SERVER_PORT=8080 \
    CLOUDBEAVER_BIND_SESSION_TO_IP=false
EXPOSE 8080

# Entrypoint / workdir are inherited from the base image (launch-product.sh).
