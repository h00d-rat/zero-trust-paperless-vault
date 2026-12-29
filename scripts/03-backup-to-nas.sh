#!/usr/bin/env bash
# ==============================================================================
# 03-backup-to-nas.sh
# Nightly automated backup:
#   1. Runs Paperless-ngx document_exporter (portable, DB-independent archive)
#   2. Creates a consistent PostgreSQL dump (fast full-state restore)
#   3. Encrypts & pushes both + Compose configs via Restic over SFTP to NAS
#   4. Applies retention policy and verifies 5% of backup chunks for integrity
#
# Expected config file: /etc/paperless-backup/backup.env (chmod 600)
#   NAS_HOST="192.168.1.XXX"               # NAS LAN IP or Tailscale IP
#   NAS_SFTP_USER="paperless-svc"
#   NAS_SFTP_PORT="22"
#   # Note: Synology DSM SFTP exposes shared folders at /<ShareName>, NOT /volume1/<ShareName>
#   NAS_RESTIC_PATH="/paperless-backups/restic"
#   SSH_KEY="/etc/paperless-backup/id_ed25519_nas"
#   RESTIC_PASSWORD_FILE="/etc/paperless-backup/restic.password"
# ==============================================================================
set -euo pipefail
umask 077

BACKUP_ENV="/etc/paperless-backup/backup.env"
COMPOSE_DIR="/opt/paperless"
PG_DUMP_FILE="${COMPOSE_DIR}/backups/paperless.pgdump"

if [[ ! -f "${BACKUP_ENV}" ]]; then
  echo "Missing ${BACKUP_ENV}. Create it before running backups." >&2
  exit 1
fi

NAS_HOST=""
NAS_SFTP_USER=""
NAS_SFTP_PORT="22"
NAS_RESTIC_PATH=""
SSH_KEY=""
RESTIC_PASSWORD_FILE=""

# shellcheck source=/dev/null
source "${BACKUP_ENV}"

: "${NAS_HOST:?Missing NAS_HOST in ${BACKUP_ENV}}"
: "${NAS_SFTP_USER:?Missing NAS_SFTP_USER in ${BACKUP_ENV}}"
: "${NAS_RESTIC_PATH:?Missing NAS_RESTIC_PATH in ${BACKUP_ENV}}"
: "${SSH_KEY:?Missing SSH_KEY in ${BACKUP_ENV}}"
: "${RESTIC_PASSWORD_FILE:?Missing RESTIC_PASSWORD_FILE in ${BACKUP_ENV}}"

export RESTIC_REPOSITORY="sftp:${NAS_SFTP_USER}@${NAS_HOST}:${NAS_RESTIC_PATH}"
export RESTIC_PASSWORD_FILE

SFTP_CMD="ssh -p ${NAS_SFTP_PORT:-22} -i ${SSH_KEY} -o BatchMode=yes -o StrictHostKeyChecking=yes ${NAS_SFTP_USER}@${NAS_HOST} -s sftp"

echo "[$(date -Iseconds)] Starting Paperless-ngx backup..."

# 1. Portable document + metadata export (readable even without Paperless/Postgres)
echo "[1/5] Running document_exporter..."
docker compose -f "${COMPOSE_DIR}/docker-compose.yml" exec -T webserver \
  document_exporter ../export --compare-checksums --delete --no-progress-bar

# 2. Consistent PostgreSQL binary dump
echo "[2/5] Dumping PostgreSQL database..."
mkdir -p "${COMPOSE_DIR}/backups"
chmod 700 "${COMPOSE_DIR}/backups"
docker compose -f "${COMPOSE_DIR}/docker-compose.yml" exec -T db \
  pg_dump -U paperless -Fc paperless > "${PG_DUMP_FILE}.tmp"
mv "${PG_DUMP_FILE}.tmp" "${PG_DUMP_FILE}"
chmod 600 "${PG_DUMP_FILE}"

# 3. Encrypted incremental backup to NAS via Restic over SFTP
echo "[3/5] Pushing encrypted snapshot to backup NAS..."
restic -o "sftp.command=${SFTP_CMD}" backup \
  "${COMPOSE_DIR}/export" \
  "${PG_DUMP_FILE}" \
  "${COMPOSE_DIR}/docker-compose.yml" \
  "${COMPOSE_DIR}/docker-compose.env" \
  --tag paperless-nightly

# 4. Retention pruning (Synology Immutable Snapshots still protect prior NAS states)
echo "[4/5] Applying retention policy..."
restic -o "sftp.command=${SFTP_CMD}" forget \
  --keep-daily 14 \
  --keep-weekly 8 \
  --keep-monthly 12 \
  --keep-yearly 5 \
  --prune

# 5. Periodic data integrity check (reads 5% of packed blobs each run)
echo "[5/5] Verifying repository integrity..."
restic -o "sftp.command=${SFTP_CMD}" check --read-data-subset=5%

echo "[$(date -Iseconds)] Paperless-ngx backup finished cleanly."
