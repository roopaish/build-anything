#!/usr/bin/env bash
# Goes back to the previous release (or the one named). The database isn't changed: migrations only move forward,
# so each one must keep working with the release before it. For lost data, see deploy/restore.sh.
# Usage: deploy/rollback.sh .env.production [release]
set -euo pipefail
ENV_FILE="${1:?usage: deploy/rollback.sh <env file> [release]}"
# shellcheck source=deploy/lib.sh
. "$(dirname "$0")/lib.sh"
to="${2:-$(previous)}"
[ -n "$to" ] || die "no previous release recorded"
from=$(current)
say "Rolling $PROJECT back from ${from:-nothing} to $to"
TAG="$to" deploy/switch.sh "$ENV_FILE" || die "$to didn't come up"
printf '%s' "$from" > "$STATE/previous"
printf '%s' "$to" > "$STATE/current"
say "$to is live"
