#!/usr/bin/env bash
# Removes release images and web files beyond the newest five, never the current or previous one.
# Usage: deploy/prune.sh .env.production
set -euo pipefail
ENV_FILE="${1:?usage: deploy/prune.sh <env file>}"
# shellcheck source=deploy/lib.sh
. "$(dirname "$0")/lib.sh"
[ -d "$RELEASES" ] || exit 0
keep=" $(current) $(previous) "
find "$RELEASES" -mindepth 1 -maxdepth 1 -type d -printf '%T@ %f\n' | sort -rn | tail -n +6 | cut -d' ' -f2- | while read -r old; do
  case "$keep" in *" $old "*) continue ;; esac
  find "${RELEASES:?}/${old:?}" -depth -delete
  docker image rm "$PROJECT-api:$old" "$PROJECT-backup:$old" >/dev/null 2>&1 || true
  echo "removed $old"
done
