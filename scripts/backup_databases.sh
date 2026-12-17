#!/usr/bin/env bash
# Nightly backup of the Postgres databases (build step 23f; metabase added in 24f).
# For each database: dump it with the Postgres container's own pg_dump, check
# the dump can be read, copy it to Cloudflare R2 and keep 14 days on the VPS.
# A failure in one database doesn't stop the others; the script exits non-zero
# at the end if any of them failed.
# healthchecks.io gets /start at the beginning, /fail if anything failed and a
# plain ping when every database succeeded. Run by phillip's crontab at 10:00 UTC.
# Secrets come from .env and are never printed. Never add -v, -vv or --dump to
# rclone: debug output logs the R2 keys in plain text.

set -euo pipefail
umask 077

cd "$(dirname "$0")/.."

BUCKET="pjdatalabs-backups"
BACKUP_ROOT="$HOME/backups"
# Each database is dumped as the role of the same name (its owner) over the
# container's local socket, so no password is needed.
# metabase first: its dashboards can't be rebuilt by the pipeline; the warehouse can.
DATABASES=(metabase warehouse)

log() { echo "$(date -u '+%F %T') UTC  $*"; }

# Read only the four names this script needs from .env (no `source`).
if [ ! -f .env ]; then
  log "ERROR: .env not found in $(pwd)"
  exit 1
fi
for name in HEALTHCHECK_BACKUP_URL R2_ACCESS_KEY_ID R2_SECRET_ACCESS_KEY R2_ENDPOINT; do
  value="$(grep "^${name}=" .env | cut -d= -f2- || true)"
  if [ -z "$value" ]; then
    log "ERROR: $name is missing or empty in .env"
    exit 1
  fi
  printf -v "$name" '%s' "$value"
done
unset value

# rclone remote "r2", defined only by environment variables (no rclone.conf).
export RCLONE_CONFIG_R2_TYPE=s3
export RCLONE_CONFIG_R2_PROVIDER=Cloudflare
export RCLONE_CONFIG_R2_ACCESS_KEY_ID="$R2_ACCESS_KEY_ID"
export RCLONE_CONFIG_R2_SECRET_ACCESS_KEY="$R2_SECRET_ACCESS_KEY"
export RCLONE_CONFIG_R2_ENDPOINT="$R2_ENDPOINT"
export RCLONE_CONFIG_R2_NO_CHECK_BUCKET=true  # token can't create buckets
export RCLONE_CONFIG_R2_NO_HEAD=true          # R2 returns 501 on rclone 1.60's read-back

# A failed ping is logged but never stops the backup or hides the real error.
ping_hc() {
  curl -fs -m 10 --retry 3 -o /dev/null "${HEALTHCHECK_BACKUP_URL}$1" \
    || log "WARNING: healthchecks.io ping '${1:-success}' failed (curl exit $?)"
}

finish() {
  local status=$?
  if [ "$status" -ne 0 ]; then
    log "ERROR: backup failed (exit $status)"
    ping_hc /fail
  fi
}
trap finish EXIT
trap 'log "ERROR: command failed on line $LINENO"' ERR

# Back up one database. Returns 1 on any failure instead of exiting, so the
# next database still runs. Bash switches set -e off inside a function called
# from `if`, so every step checks its own result.
backup_db() {
  local db="$1"
  local dir="$BACKUP_ROOT/$db"
  local file="$dir/${db}_$(date -u +%F).dump"
  local tmp="$file.partial"
  local tables

  log "[$db] Started: $file"
  mkdir -p "$dir" || { log "[$db] ERROR: can't create $dir"; return 1; }

  # Dump to a .partial file first, so a failed dump never looks complete.
  if ! docker exec postgres pg_dump -U "$db" -Fc "$db" > "$tmp"; then
    log "[$db] ERROR: pg_dump failed"
    rm -f "$tmp"
    return 1
  fi

  # Check the dump can be read and contains table data.
  if ! docker exec -i postgres pg_restore --list < "$tmp" > "$tmp.list"; then
    log "[$db] ERROR: dump can't be read by pg_restore"
    rm -f "$tmp" "$tmp.list"
    return 1
  fi
  tables="$(grep -c 'TABLE DATA' "$tmp.list" || true)"
  rm -f "$tmp.list"
  if [ "$tables" -lt 1 ]; then
    log "[$db] ERROR: dump contains no table data"
    rm -f "$tmp"
    return 1
  fi

  mv "$tmp" "$file" || { log "[$db] ERROR: can't rename the dump"; rm -f "$tmp"; return 1; }
  log "[$db] Dump OK: $(stat -c %s "$file") bytes, $tables tables with data"

  # Off-box copy. copy, never sync: a broken local folder can't wipe R2.
  # R2's lifecycle rule deletes objects 30 days after upload.
  if ! rclone -q copy "$file" "r2:$BUCKET/$db/"; then
    log "[$db] ERROR: upload to R2 failed (local dump kept)"
    return 1
  fi
  log "[$db] Uploaded to R2: $BUCKET/$db/$(basename "$file")"

  # Keep 14 days locally. Runs only after a successful upload, so failing
  # backups never delete the good ones. -mtime +13 = 14 or more whole days old.
  if ! find "$dir" -type f -name "${db}_*.dump" -mtime +13 -print -delete; then
    log "[$db] ERROR: cleanup of old dumps failed"
    return 1
  fi
  log "[$db] Done"
}

ping_hc /start
log "Backup started: ${DATABASES[*]}"

failed=()
for db in "${DATABASES[@]}"; do
  if ! backup_db "$db"; then
    failed+=("$db")
  fi
done

if [ "${#failed[@]}" -gt 0 ]; then
  log "ERROR: failed databases: ${failed[*]}"
  exit 1
fi

ping_hc ""
log "Backup finished"
