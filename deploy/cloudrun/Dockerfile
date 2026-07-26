# Canonical Cloud Run Dockerfile lives at the repo root:
#   apps/cloudbeaver/Dockerfile
#
# Kept so older docs/scripts that use
#   docker build -f deploy/cloudrun/Dockerfile
# still work.
#
# syntax=docker/dockerfile:1
ARG CB_VERSION=26.1.3

FROM node:22-bookworm AS webbuild
ENV NODE_OPTIONS=--max-old-space-size=6144
WORKDIR /build/webapp
COPY webapp/ ./
COPY server/bundles/ /build/server/bundles/
RUN corepack enable && corepack prepare yarn@4.14.1 --activate
RUN yarn install
RUN yarn workspace @cloudbeaver/product-default run bundle

ARG CB_VERSION
FROM dbeaver/cloudbeaver:${CB_VERSION}
RUN rm -rf /opt/cloudbeaver/web/*
COPY --from=webbuild /build/webapp/packages/product-default/lib/ /opt/cloudbeaver/web/
RUN find /opt/cloudbeaver/web -type d -exec chmod 755 {} \; && \
    find /opt/cloudbeaver/web -type f -exec chmod 644 {} \;
ENV CLOUDBEAVER_WEB_SERVER_PORT=8080 \
    CLOUDBEAVER_BIND_SESSION_TO_IP=false
EXPOSE 8080
