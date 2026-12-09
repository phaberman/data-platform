#!/usr/bin/env bash
# Nightly backup of the warehouse database (build step 23f).
# Dumps it with the Postgres container's own pg_dump, checks the dump can be
# read, copies it to Cloudflare R2 and keeps 14 days on the VPS.
# healthchecks.io gets /start at the beginning, /fail on any error and a plain
# ping on success. Run by phillip's crontab at 10:00 UTC.
# Secrets come from .env and are never printed. Never add -v, -vv or --dump to
# rclone: debug output logs the R2 keys in plain text.

set -euo pipefail
umask 077

cd "$(dirname "$0")/.."

BUCKET="pjdatalabs-backups"
BACKUP_DIR="$HOME/backups/warehouse"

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

file="$BACKUP_DIR/warehouse_$(date -u +%F).dump"
tmp="$file.partial"

finish() {
  local status=$?
  if [ "$status" -ne 0 ]; then
    rm -f "$tmp" "$tmp.list"
    log "ERROR: backup failed (exit $status)"
    ping_hc /fail
  fi
}
trap finish EXIT
trap 'log "ERROR: command failed on line $LINENO"' ERR

ping_hc /start
log "Backup started: $file"

# Dump to a .partial file first, so a failed dump never looks complete.
docker exec postgres pg_dump -U warehouse -Fc warehouse > "$tmp"

# Check the dump can be read and contains table data.
docker exec -i postgres pg_restore --list < "$tmp" > "$tmp.list"
tables="$(grep -c 'TABLE DATA' "$tmp.list" || true)"
rm -f "$tmp.list"
if [ "$tables" -lt 1 ]; then
  log "ERROR: dump contains no table data"
  exit 1
fi

mv "$tmp" "$file"
log "Dump OK: $(stat -c %s "$file") bytes, $tables tables with data"

# Off-box copy. copy, never sync: a broken local folder can't wipe R2.
# R2's lifecycle rule deletes objects 30 days after upload.
rclone -q copy "$file" "r2:$BUCKET/warehouse/"
log "Uploaded to R2: $BUCKET/warehouse/$(basename "$file")"

# Keep 14 days locally. Runs only after a successful upload, so failing
# backups never delete the good ones. -mtime +13 = 14 or more whole days old.
find "$BACKUP_DIR" -type f -name 'warehouse_*.dump' -mtime +13 -print -delete

ping_hc ""
log "Backup finished"
