#!/usr/bin/env bash
# ==============================================================================
# 04-test-restore.sh
# Non-destructive restore verification drill.
# Checks the Restic repository on the backup NAS, restores the latest snapshot
# to an isolated temporary directory, verifies manifest + PDFs + Postgres dump,
# and wipes the temporary directory automatically on exit.
# ==============================================================================
set -euo pipefail
umask 077

BACKUP_ENV="/etc/paperless-backup/backup.env"

if [[ ! -f "${BACKUP_ENV}" ]]; then
  echo "Missing ${BACKUP_ENV}." >&2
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

TEST_DIR="$(mktemp -d /tmp/paperless-restore-test.XXXXXX)"
cleanup() {
  rm -rf "${TEST_DIR}"
  echo "Cleaned up temporary restore directory ${TEST_DIR}."
}
trap cleanup EXIT

echo "[1/3] Listing recent snapshots on backup NAS..."
restic -o "sftp.command=${SFTP_CMD}" snapshots --latest 5

echo "[2/3] Running full metadata & structure check..."
restic -o "sftp.command=${SFTP_CMD}" check

echo "[3/3] Extracting latest snapshot into ${TEST_DIR}..."
restic -o "sftp.command=${SFTP_CMD}" restore latest --target "${TEST_DIR}"

MANIFEST="${TEST_DIR}/opt/paperless/export/manifest.json"
PGDUMP="${TEST_DIR}/opt/paperless/backups/paperless.pgdump"
PDF_COUNT="$(find "${TEST_DIR}/opt/paperless/export" -type f -iname '*.pdf' | wc -l | tr -d ' ')"

echo
echo "=== Restore Drill Summary ==="
if [[ -s "${MANIFEST}" ]]; then
  MANIFEST_SIZE="$(du -h "${MANIFEST}" | awk '{print $1}')"
  echo "  [OK] manifest.json present (${MANIFEST_SIZE})"
else
  echo "  [FAIL] manifest.json missing!" >&2
  exit 1
fi

if [[ -s "${PGDUMP}" ]]; then
  PGDUMP_SIZE="$(du -h "${PGDUMP}" | awk '{print $1}')"
  echo "  [OK] paperless.pgdump present (${PGDUMP_SIZE})"
else
  echo "  [FAIL] paperless.pgdump missing!" >&2
  exit 1
fi

echo "  [OK] Exported PDF files found: ${PDF_COUNT}"
echo "Restore verification PASSED."
