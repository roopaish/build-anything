#!/bin/sh
# Runs inside the backup container.
#   nightly                     one backup a day at BACKUP_HOUR_UTC (the default)
#   once                        one backup now
#   list                        what can be restored
#   restore <stamp|latest>      replaces DATABASE_URL's contents and /data/uploads (use deploy/restore.sh)
#   drill [stamp|latest]        restores into a scratch database, checks it and drops it (use deploy/restore-drill.sh)
# Files are encrypted with BACKUP_PASSPHRASE (AES-256, PBKDF2) and end in .enc. Lose the passphrase and they are gone.
# Outside staging a backup without a passphrase (16+ characters) is refused: it holds every user's data.
# Adapt in drill(): DRILL_TABLES (tables to count) and DRILL_UPLOADS_SQL (a query listing every file name the database expects).
set -eu
umask 077
DIR="${BACKUP_PATH:-/backups}"
DAYS="${BACKUP_DAYS:-14}"
HOUR="${BACKUP_HOUR_UTC:-3}" # pick a quiet hour for your users
ITER=600000

ping() {
  [ -n "${BACKUP_PING_URL:-}" ] || return 0
  curl -fsS -m 15 --retry 3 -o /dev/null "$BACKUP_PING_URL$1" || echo "ping failed" >&2
}

needs_key() {
  [ "${APP_ENV:-production}" = staging ] && return 0
  key="${BACKUP_PASSPHRASE:-}"
  [ "${#key}" -ge 16 ] && return 0
  echo "refusing to write an unencrypted backup: set BACKUP_PASSPHRASE (16+ characters) in deploy/backup.env" >&2
  exit 1
}

seal() { # seal <plain file> <final name>; replaces the plain file with its final form
  if [ -n "${BACKUP_PASSPHRASE:-}" ]; then
    openssl enc -aes-256-cbc -pbkdf2 -iter "$ITER" -salt -pass env:BACKUP_PASSPHRASE -in "$1" -out "$1.enc"
    rm -f "$1"
    mv "$1.enc" "$DIR/$2.enc"
  else
    mv "$1" "$DIR/$2"
  fi
}

unseal() { # unseal <name without .enc> <output file>
  if [ -f "$DIR/$1.enc" ]; then
    [ -n "${BACKUP_PASSPHRASE:-}" ] || { echo "$1 is encrypted: set BACKUP_PASSPHRASE" >&2; exit 1; }
    openssl enc -d -aes-256-cbc -pbkdf2 -iter "$ITER" -pass env:BACKUP_PASSPHRASE -in "$DIR/$1.enc" -out "$2"
  elif [ -f "$DIR/$1" ]; then
    cp "$DIR/$1" "$2"
  else
    echo "no backup called $1" >&2
    exit 1
  fi
}

stamps() { find "$DIR" -maxdepth 1 -name 'sums-*.sha256' | sed 's/.*sums-\(.*\)\.sha256/\1/' | sort; }

pick() { # latest or a given stamp, checksums verified
  stamp="${1:-latest}"
  [ "$stamp" != latest ] || stamp=$(stamps | tail -n 1)
  [ -n "$stamp" ] || { echo "no backups in $DIR" >&2; exit 1; }
  (cd "$DIR" && sha256sum -c "sums-$stamp.sha256" >&2)
}

backup_once() {
  needs_key
  stamp=$(date -u +%Y%m%d-%H%M%S)
  tmp="$DIR/.tmp-$stamp"
  mkdir "$tmp"
  trap 'rm -rf "${tmp:?}"' EXIT
  # The dump first: every file it mentions is then in the archive that follows.
  pg_dump --format=custom --file="$tmp/db" "$DATABASE_URL"
  pg_restore --list "$tmp/db" >/dev/null
  tar -C /data -czf "$tmp/uploads" uploads
  seal "$tmp/db" "db-$stamp.dump"
  seal "$tmp/uploads" "uploads-$stamp.tar.gz"
  # Written last, so a half-finished backup never looks restorable.
  (cd "$DIR" && sha256sum "db-$stamp.dump"* "uploads-$stamp.tar.gz"* > "$tmp/sums" && mv "$tmp/sums" "sums-$stamp.sha256")
  if [ -n "${RCLONE_REMOTE:-}" ] && [ -z "${BACKUP_PASSPHRASE:-}" ]; then
    echo "error: RCLONE_REMOTE is set but BACKUP_PASSPHRASE is empty; not copying an unencrypted backup off the server" >&2
    ping /fail
    exit 1
  elif [ -n "${RCLONE_REMOTE:-}" ]; then
    rclone copy "$DIR" "$RCLONE_REMOTE" --include "*-$stamp.*" --retries 3 --low-level-retries 5
    # Only after tonight's copy is safely there.
    rclone delete "$RCLONE_REMOTE" --min-age "${BACKUP_OFFSITE_DAYS:-60}d" --include "db-*" --include "uploads-*" --include "sums-*"
  else
    echo "warning: RCLONE_REMOTE is not set, this backup exists only on this server" >&2
  fi
  find "$DIR" -maxdepth 1 \( -name 'db-*' -o -name 'uploads-*' -o -name 'sums-*' \) -mtime "+$DAYS" -delete
  date -u +%s > "$DIR/.last-success"
  echo "backup $stamp done"
}

load() { # load <dump> <url>: replaces the contents in one transaction, so an error leaves the database as it was
  echo 'set client_min_messages = warning; drop schema if exists drizzle cascade; drop schema if exists public cascade; create schema public;' > "$work/sql"
  pg_restore --no-owner --no-privileges -f "$work/body" "$1"
  sed 's/^CREATE SCHEMA public;$/CREATE SCHEMA IF NOT EXISTS public;/' "$work/body" >> "$work/sql"
  psql "$2" -q -v ON_ERROR_STOP=1 --single-transaction -f "$work/sql" >/dev/null
}

restore() {
  pick "${1:-latest}"
  work=$(mktemp -d)
  trap 'rm -rf "${work:?}"' EXIT
  unseal "db-$stamp.dump" "$work/db"
  unseal "uploads-$stamp.tar.gz" "$work/uploads"
  pg_restore --list "$work/db" >/dev/null
  tar -tzf "$work/uploads" >/dev/null
  load "$work/db" "$DATABASE_URL"
  find /data/uploads -mindepth 1 -delete
  tar -C /data -xzpf "$work/uploads"
  echo "restored $stamp"
}

drill() {
  pick "${1:-latest}"
  work=$(mktemp -d)
  scratch="drill_$(date -u +%s)"
  base="${DATABASE_URL%/*}"
  trap 'psql "$base/postgres" -q -c "drop database if exists $scratch" >/dev/null 2>&1 || true; rm -rf "${work:?}"' EXIT
  unseal "db-$stamp.dump" "$work/db"
  unseal "uploads-$stamp.tar.gz" "$work/uploads"
  psql "$base/postgres" -q -c "create database $scratch"
  load "$work/db" "$base/$scratch"
  q() { psql "$base/$scratch" -At -c "$1"; }
  [ "$(q "select count(*) from ${DRILL_MIGRATIONS_TABLE:-drizzle.__drizzle_migrations}")" -gt 0 ] || { echo "drill FAILED: no migrations in the dump" >&2; exit 1; }
  for t in ${DRILL_TABLES:-users}; do echo "$t: $(q "select count(*) from $t") rows"; done
  if [ -n "${DRILL_UPLOADS_SQL:-}" ]; then
    tar -tzf "$work/uploads" | sed 's#.*/##' | sort > "$work/have"
    q "$DRILL_UPLOADS_SQL" | sort > "$work/want"
    missing=$(comm -13 "$work/have" "$work/want" | grep -c . || true)
    echo "uploads: $(grep -c . "$work/want" || true) rows, $missing without a file"
    [ "$missing" -eq 0 ] || { echo "drill FAILED: files are missing from the archive" >&2; exit 1; }
  fi
  echo "drill of $stamp passed"
}

case "${1:-nightly}" in
  once)
    ping /start
    # A child process, so set -e still stops it at the first failure.
    if "$0" run; then ping ""; else ping /fail; echo "backup FAILED" >&2; exit 1; fi
    ;;
  run) backup_once ;;
  list) stamps ;;
  restore) restore "${2:-latest}" ;;
  drill) drill "${2:-latest}" ;;
  healthy) [ $(( $(date -u +%s) - $(cat "$DIR/.last-success") )) -lt 93600 ] ;;
  nightly)
    last=$(cat "$DIR/.last-success" 2>/dev/null || echo 0)
    [ $(( $(date -u +%s) - last )) -lt 90000 ] || "$0" once || true
    while true; do
      now=$(date -u +%s)
      target=$(( now / 86400 * 86400 + HOUR * 3600 ))
      [ "$target" -gt "$now" ] || target=$(( target + 86400 ))
      # In the background, so a stop signal is handled at once.
      sleep $(( target - now )) &
      trap 'kill $! 2>/dev/null; exit 0' TERM INT
      wait $!
      "$0" once || true
    done
    ;;
  *) echo "usage: backup nightly|once|list|restore|drill" >&2; exit 1 ;;
esac
