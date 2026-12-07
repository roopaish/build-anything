#!/usr/bin/env bash
# Everything Caddy serves, for one env file: one folder per web app, plus site/ and well-known/ if the project has them.
# Can run on a laptop when the server is short of memory, then: WEB_FROM=<folder> deploy/deploy.sh <env file>.
# Usage: deploy/build-release.sh .env.production <folder>
set -euo pipefail
ENV_FILE="${1:?usage: deploy/build-release.sh <env file> <folder>}"
out="${2:?usage: deploy/build-release.sh <env file> <folder>}"
# shellcheck source=deploy/lib.sh
. "$(dirname "$0")/lib.sh"
command -v bun >/dev/null || die "Bun isn't installed; build on another machine and set WEB_FROM"
mkdir -p "$out"
out=$(cd "$out" && pwd)
bun install --frozen-lockfile
api=$(get PUBLIC_URL)
for app in $WEB_APPS; do
  say "Building $app"
  # Adapt: the app's production build, with the API origin baked in. Examples:
  #   Vite:     (cd "apps/$app" && VITE_API_URL="$api" bunx vite build --outDir "$out/$app")
  #   Expo web: (cd "apps/$app" && CI=1 EXPO_PUBLIC_API_URL="$api" bunx expo export --platform web --output-dir "$out/$app")
  (cd "apps/$app" && VITE_API_URL="$api" bunx vite build --outDir "$out/$app" --emptyOutDir)
done
# Optional: a static marketing site rendered with the env file's public values (hosts, company details).
#   bun deploy/build-site.ts "$ENV_FILE" "$out/site"
# Optional: app links (assetlinks.json, apple-app-site-association) into "$out/well-known/<app>/".
