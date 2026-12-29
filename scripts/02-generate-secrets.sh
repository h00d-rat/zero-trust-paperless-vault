#!/usr/bin/env bash
# ==============================================================================
# 02-generate-secrets.sh
# Safely generates random secrets directly on the Paperless VM without
# committing secrets to Git or printing them to terminal logs.
# ==============================================================================
set -euo pipefail
umask 077

if [[ "${EUID}" -ne 0 ]]; then
  echo "Please run as root (sudo bash $0)." >&2
  exit 1
fi

TEMPLATE="/opt/paperless/docker-compose.env.template"
ENV_FILE="/opt/paperless/docker-compose.env"
RESTIC_PW_FILE="/etc/paperless-backup/restic.password"

if [[ ! -f "${TEMPLATE}" ]]; then
  echo "Missing ${TEMPLATE}. Copy docker-compose.env.template to /opt/paperless/ first." >&2
  exit 1
fi

if [[ -f "${ENV_FILE}" ]]; then
  echo "Refusing to overwrite existing ${ENV_FILE}. Remove it manually only if starting fresh." >&2
  exit 1
fi

if grep -q "YOUR-TAILNET" "${TEMPLATE}"; then
  echo "WARNING: PAPERLESS_URL in ${TEMPLATE} still contains 'YOUR-TAILNET'."
  echo "Update PAPERLESS_URL in ${ENV_FILE} before starting Paperless-ngx."
fi

SECRET_KEY="$(openssl rand -hex 32)"
DB_PASSWORD="$(openssl rand -hex 24)"

cp "${TEMPLATE}" "${ENV_FILE}"
sed -i "s|__GENERATE_SECRET_KEY__|${SECRET_KEY}|g" "${ENV_FILE}"
sed -i "s|__GENERATE_DB_PASSWORD__|${DB_PASSWORD}|g" "${ENV_FILE}"
chmod 600 "${ENV_FILE}"

echo "Created ${ENV_FILE} (mode 600)."

mkdir -p /etc/paperless-backup
chmod 700 /etc/paperless-backup

if [[ ! -f "${RESTIC_PW_FILE}" ]]; then
  openssl rand -hex 32 > "${RESTIC_PW_FILE}"
  chmod 600 "${RESTIC_PW_FILE}"
  echo "Created ${RESTIC_PW_FILE} (mode 600)."
else
  echo "Keeping existing ${RESTIC_PW_FILE}."
fi

echo
echo "IMPORTANT — Save these recovery secrets in your password manager + physical safe:"
echo "  - Your VM LUKS disk encryption passphrase"
echo "  - Your Restic repository password: sudo cat ${RESTIC_PW_FILE}"
echo "  - Your Paperless-ngx admin login + MFA TOTP recovery codes (created next)"
echo "(Tip: clear your terminal scrollback after viewing ${RESTIC_PW_FILE}.)"
