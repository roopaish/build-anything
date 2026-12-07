#!/usr/bin/env bash
# Replaces the live database and uploads with a backup. Stops the API meanwhile, and takes a fresh backup first.
# Usage: deploy/restore.sh .env.production [stamp|latest]      stamps: deploy/restore.sh .env.production list
set -euo pipefail
ENV_FILE="${1:?usage: deploy/restore.sh <env file> [stamp|latest|list]}"
# shellcheck source=deploy/lib.sh
. "$(dirname "$0")/lib.sh"
backups_on || die "built-in backups are off; set BACKUPS=on in $ENV_FILE to use them"
what="${2:-latest}"
TAG="${TAG:-$(current)}"
export TAG="${TAG:-latest}"
if [ "$what" = list ]; then dc run --rm -T --no-deps backup list; exit 0; fi
# Settled now: the safety backup below would otherwise become the latest.
if [ "$what" = latest ]; then what=$(dc run --rm -T --no-deps backup list | tail -n 1); fi
[ -n "$what" ] || die "no backups"
if [ "${YES:-}" != "$PROJECT" ]; then
  read -r -p "This replaces everything in $PROJECT with backup $what. Type $PROJECT to go on: " answer
  [ "$answer" = "$PROJECT" ] || die "stopped"
fi
say "Backing up what is there now"
dc run --rm -T backup once || { [ "${FORCE:-0}" = 1 ] || die "that backup failed; FORCE=1 restores anyway"; }
say "Stopping the API"
dc stop api
say "Restoring $what"
dc run --rm -T backup restore "$what" || { dc start api; die "restore failed; the API is running again, check its data"; }
# Brings an older backup up to this release's schema.
dc run --rm -T migrate
dc up -d --no-build
wait_healthy || die "restored, but the API isn't healthy"
say "Restored $what"
