#!/usr/bin/env bash
# Builds and starts a release; goes back to the previous one if it doesn't come up healthy.
# Usage: deploy/deploy.sh .env.production
#   WEB_FROM=dir        use web files built elsewhere (by deploy/build-release.sh) instead of building here
#   ALLOW_DIRTY=1       deploy uncommitted changes
#   ALLOW_SELF_SIGNED=1 for trials on a test machine
#   SKIP_PUBLIC=1       skip the check through Caddy (no DNS yet)
set -euo pipefail
ENV_FILE="${1:?usage: deploy/deploy.sh <env file>}"
# shellcheck source=deploy/lib.sh
. "$(dirname "$0")/lib.sh"

deploy/preflight.sh "$ENV_FILE"
TAG=$(git rev-parse --short=12 HEAD)
if [ -n "$(git status --porcelain --untracked-files=no)" ]; then
  [ "${ALLOW_DIRTY:-0}" = 1 ] || die "uncommitted changes; commit them or set ALLOW_DIRTY=1"
  TAG="$TAG-dirty-$(date -u +%H%M%S)"
fi
export TAG
OLD=$(current)
say "Release $TAG to $PROJECT (running: ${OLD:-nothing})"

say "Building images"
if backups_on; then dc build api backup; else dc build api; fi

say "Checking the API's own settings"
# Adapt: whatever imports and validates the API's env, inside the image that will run.
dc run --rm --no-deps -T api bun -e 'await import("./src/env.ts"); console.log("settings ok")'

if [ ! -d "$RELEASES/$TAG" ]; then
  # Built aside, then moved: a half-built release is never live.
  staged="$RELEASES/$TAG.part-$$"
  mkdir -p "$RELEASES"
  if [ -n "${WEB_FROM:-}" ]; then
    cp -R "$WEB_FROM" "$staged"
  else
    say "Building the web apps"
    deploy/build-release.sh "$ENV_FILE" "$staged"
  fi
  mv "$staged" "$RELEASES/$TAG"
fi

dc up -d --wait db
if [ -n "$OLD" ] && ! backups_on; then
  echo "  warning: built-in backups are off (BACKUPS=off); make sure your own backup is recent before this migrates" >&2
elif [ -n "$OLD" ]; then
  say "Backing up before migrating"
  mkdir -p "$(get BACKUP_DIR ./backups)"
  dc run --rm -T backup once
fi

say "Migrating"
# A failure here leaves the running release untouched.
dc run --rm -T migrate || die "migration failed; $PROJECT still runs ${OLD:-nothing}"

say "Starting"
ok=1
activate_web "$TAG"
dc up -d --no-build --remove-orphans || ok=0
if [ "$ok" = 1 ]; then wait_healthy || ok=0; fi
if [ "$ok" = 1 ] && [ "${SKIP_PUBLIC:-0}" != 1 ]; then public_healthy || ok=0; fi

if [ "$ok" != 1 ]; then
  dc logs --tail 40 api migrate proxy >&2 || true
  [ -n "$OLD" ] || die "the first release didn't come up; see the logs above"
  say "Not healthy: going back to $OLD"
  TAG="$OLD" deploy/switch.sh "$ENV_FILE" || die "the old release didn't come up either"
  die "$TAG failed and $OLD is running again. The new migrations stay applied."
fi

mkdir -p "$STATE"
if [ "$OLD" != "$TAG" ]; then printf '%s' "$OLD" > "$STATE/previous"; fi
printf '%s' "$TAG" > "$STATE/current"
say "$TAG is live (older releases: deploy/prune.sh)"
