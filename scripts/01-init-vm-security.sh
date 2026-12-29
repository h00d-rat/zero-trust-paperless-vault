#!/usr/bin/env bash
# ==============================================================================
# 01-init-vm-security.sh
# Run on a newly installed LUKS-encrypted Debian 13 VM.
# Installs Docker Engine, Tailscale, Restic, automatic security updates,
# QEMU guest agent, and baseline UFW firewall rules.
# ==============================================================================
set -euo pipefail

if [[ "${EUID}" -ne 0 ]]; then
  echo "Please run as root (sudo bash $0)." >&2
  exit 1
fi

echo "[1/6] Updating system packages and installing baseline tools..."
apt-get update
apt-get upgrade -y
apt-get install -y \
  ca-certificates \
  curl \
  gnupg \
  lsb-release \
  ufw \
  restic \
  openssh-client \
  unattended-upgrades \
  apt-listchanges \
  qemu-guest-agent

systemctl enable --now qemu-guest-agent

echo "[2/6] Enabling automatic unattended security upgrades..."
cat >/etc/apt/apt.conf.d/20auto-upgrades <<'EOF'
APT::Periodic::Update-Package-Lists "1";
APT::Periodic::Unattended-Upgrade "1";
APT::Periodic::AutocleanInterval "7";
EOF

echo "[3/6] Installing Docker Engine and Docker Compose plugin..."
install -m 0755 -d /etc/apt/keyrings
if [[ ! -f /etc/apt/keyrings/docker.asc ]]; then
  curl -fsSL https://download.docker.com/linux/debian/gpg -o /etc/apt/keyrings/docker.asc
  chmod a+r /etc/apt/keyrings/docker.asc
fi

ARCH="$(dpkg --print-architecture)"
# shellcheck source=/dev/null
CODENAME="$(. /etc/os-release && echo "${VERSION_CODENAME}")"
cat >/etc/apt/sources.list.d/docker.list <<EOF
deb [arch=${ARCH} signed-by=/etc/apt/keyrings/docker.asc] https://download.docker.com/linux/debian ${CODENAME} stable
EOF

apt-get update
apt-get install -y docker-ce docker-ce-cli containerd.io docker-buildx-plugin docker-compose-plugin
systemctl enable --now docker

echo "[4/6] Installing Tailscale..."
if ! command -v tailscale >/dev/null 2>&1; then
  curl -fsSL https://tailscale.com/install.sh | sh
fi
systemctl enable --now tailscaled

echo "[5/6] Creating Paperless & backup directories with strict permissions..."
mkdir -p /opt/paperless/export /opt/paperless/consume /opt/paperless/backups
mkdir -p /etc/paperless-backup
chmod 700 /etc/paperless-backup /opt/paperless/backups

echo "[6/6] Configuring baseline UFW firewall..."
# Keeps rate-limited SSH open temporarily so you don't lock yourself out before
# Tailscale is authenticated. After confirming Tailscale SSH works, remove the
# generic LAN SSH rule so SSH is reachable only on tailscale0.
ufw default deny incoming
ufw default allow outgoing
ufw allow in on tailscale0 to any port 22 proto tcp comment "SSH via Tailscale"
ufw limit 22/tcp comment "Temporary rate-limited LAN SSH (tighten after Tailscale setup)"
ufw --force enable

echo
echo "Base VM setup complete!"
echo "Next steps:"
echo "  1. Run: sudo tailscale up --advertise-tags=tag:paperless"
echo "  2. Copy docker/docker-compose.yml and docker/docker-compose.env.template into /opt/paperless/"
echo "  3. Set PAPERLESS_URL in /opt/paperless/docker-compose.env.template"
echo "  4. Run: sudo bash scripts/02-generate-secrets.sh"
