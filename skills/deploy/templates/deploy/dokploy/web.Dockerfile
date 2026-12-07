# syntax=docker/dockerfile:1
# Caddy with the web apps baked in, for Dokploy (deploy/dokploy/compose.yml).
# On a plain VPS deploy/deploy.sh builds the same files into deploy/web instead.
# The env file arrives as a build secret: only public values (hosts, API origin) end up in the image.

FROM node:22-bookworm-slim AS build
COPY --from=oven/bun:1 /usr/local/bin/bun /usr/local/bin/bun
RUN ln -s /usr/local/bin/bun /usr/local/bin/bunx
WORKDIR /app
COPY . .
ARG PUBLIC_URL
RUN --mount=type=secret,id=env,required=true \
    test -n "$PUBLIC_URL" \
    && deploy/build-release.sh /run/secrets/env /out

FROM caddy:2-alpine
COPY deploy/Caddyfile /etc/caddy/Caddyfile
COPY --from=build /out /srv
