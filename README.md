# Zero-Trust Self-Hosted Paperless-ngx Vault

[![CI](https://github.com/h00d-rat/zero-trust-paperless-vault/actions/workflows/ci.yml/badge.svg)](https://github.com/h00d-rat/zero-trust-paperless-vault/actions/workflows/ci.yml)
[![License: MIT](https://img.shields.io/badge/License-MIT-blue.svg)](LICENSE)

A hardened, defense-in-depth infrastructure blueprint for self-hosting a private personal document vault (**Paperless-ngx**) covering banking, insurance, medical history, taxes, property, and identity records—built with **zero public port exposure**, **LUKS full-disk encryption**, **immutable WORM backups**, and **automated restore verification**.

---

## Architecture Overview

```mermaid
flowchart TD
    Client["macOS / iOS Clients • Browser & Swift Paperless"]
    Client -->|"Tailscale WireGuard + Auto HTTPS (443) • ACL-Restricted"| TS

    subgraph Proxmox["Proxmox VE Host • Dedicated KVM VM: paperless-vault (Debian 13 + LUKS FDE)"]
        FW["Proxmox Firewall + UFW • Default DROP Inbound"]
        TS["Tailscale Serve • Private HTTPS Proxy"]
        APP["Paperless-ngx (127.0.0.1:8000) • TOTP MFA • Signups Disabled"]
        DB["PostgreSQL 18 + Valkey 9 • Local Encrypted NVMe"]
        OCR["Hardened Gotenberg 8 (No JS) + Apache Tika"]
        TS --> APP
        APP --> DB
        APP --> OCR
    end

    APP -->|"Nightly 03:15 AM (systemd) • document_exporter + pg_dump -> Restic AES-256 over SFTP"| NAS

    subgraph Synology["Synology NAS • DSM 7.2+ / Btrfs"]
        NAS["Encrypted Share: paperless-backups • Least-Privilege SFTP User"]
        SNAP["Immutable Btrfs Snapshots • 04:30 AM • 14-30 Day WORM Lock"]
        NAS --> SNAP
    end

    SNAP -->|"Nightly 05:00 AM • Hyper Backup (Client-Side Encrypted)"| Cloud["Offsite Cloud Storage • Backblaze B2 / Synology C2 / R2 / Wasabi"]
```

---

## Threat Model & Security Controls

| Threat Vector | Concrete Mitigation |
| :--- | :--- |
| **Physical Hardware Theft** | Guest-level **LUKS full-disk encryption** inside a dedicated KVM VM keeps PostgreSQL, OCR full-text indexes, and all stored PDFs encrypted at rest; reboots require manual unlock via console or optional pre-boot SSH (`dropbear-initramfs`). |
| **Internet Scanning & Exploitation** | **Zero exposed router ports** and no cloud relay/QuickConnect. Paperless binds strictly to `127.0.0.1:8000` and is published exclusively over **Tailscale Serve** with automatic Let's Encrypt TLS. |
| **Lateral Movement on Home LAN** | Dedicated KVM VM provides kernel isolation from other homelab workloads; **Proxmox Firewall + UFW** enforce default `DROP` inbound; **Tailscale ACLs** restrict `tag:paperless:443` and `:22` exclusively to your personal identity. |
| **Account Takeover / Unauthorized Access** | Public registration disabled (`PAPERLESS_ACCOUNT_ALLOW_SIGNUPS=false`), strong generated `PAPERLESS_SECRET_KEY`, and **built-in TOTP MFA** enforced immediately on first login. |
| **Malicious Document Rendering** | **Gotenberg 8** runs with `--chromium-disable-javascript=true` and `--chromium-allow-list=file:///tmp/.*` on an isolated `document-processing` Docker network. |
| **Ransomware or Compromised App VM** | No standing NFS/SMB mounts from the VM to backup storage. Backups push via **Restic** over SFTP using a dedicated least-privilege NAS account locked to one encrypted share, backed by **14–30 day Immutable Btrfs Snapshots (WORM)** that the VM cannot delete or alter. |
| **Silent Corruption or App Lock-In** | Dual export (**`document_exporter`** + **`pg_dump`**) preserves human-readable folder trees recoverable even without Paperless-ngx; Btrfs data checksums, nightly `restic check --read-data-subset=5%`, and **`04-test-restore.sh`** verify backups continuously. |

---

## Architecture Decision Records (ADRs)

| Decision | Choice | Rationale |
| :--- | :--- | :--- |
| **Isolation Boundary** | Dedicated **KVM VM** over unprivileged LXC | Guarantees kernel isolation from other homelab containers, clean Docker networking, and guest-level **LUKS full-disk encryption**. |
| **Compute vs. Storage Split** | Run Paperless on **Proxmox NVMe mini-PC** (e.g., 4-core Intel N150, 16 GB RAM); back up to **Synology NAS** (e.g., DS1522+) | OCR (Tesseract), Gotenberg, and Apache Tika benefit heavily from multi-core CPU and local NVMe IOPS, while the NAS excels at redundant RAID/Btrfs storage, WORM snapshots, and offsite replication. |
| **Database & Media Placement** | Keep PostgreSQL, Valkey, search index, and `media/` on **local encrypted NVMe** | Prevents SQLite/PostgreSQL lock corruption or stale mounts during NAS reboots/DSM updates and maintains a strict push-only boundary to backup storage. |
| **Remote Access** | **Tailscale Serve** (`127.0.0.1:8000` → WireGuard HTTPS) | Zero open firewall ports, automatic valid HTTPS certificates (required for secure cookies & WebAuthn/passkeys), and identity-aware ACLs. |
| **Backup Format** | **`document_exporter` + `pg_dump` → Restic (AES-256)** | `document_exporter` guarantees tool-independent PDF recovery; `pg_dump` enables fast full-state database restores; Restic adds client-side deduplicated encryption before bits leave the VM. |
| **Container Runtime Pinning** | `postgres:18` (`/var/lib/postgresql`), `valkey:9-alpine`, `gotenberg:8` | Accounts for PostgreSQL 18's updated `PGDATA` volume path, adds healthchecks to prevent cold-boot race conditions after LUKS unlock, and hardens Gotenberg Chromium flags. |

---

## Repository Structure

| Path | Purpose |
| :--- | :--- |
| `.github/workflows/ci.yml` | GitHub Actions CI: `bash -n`, `shellcheck`, `docker compose config`, and `gitleaks` secret scanning |
| `docker/docker-compose.yml` | Hardened Paperless-ngx stack (localhost-only, PostgreSQL 18, Valkey 9, hardened Gotenberg 8, Tika) |
| `docker/docker-compose.env.template` | Environment variables template with placeholders (copy & populate on-VM only) |
| `scripts/01-init-vm-security.sh` | Debian 13 post-install setup: `unattended-upgrades`, QEMU guest agent, Docker, Tailscale, Restic, UFW |
| `scripts/02-generate-secrets.sh` | Generates cryptographically strong secrets directly on the VM (`umask 077`, `chmod 600`) |
| `scripts/03-backup-to-nas.sh` | Nightly `document_exporter` + `pg_dump` + encrypted Restic SFTP push + retention prune + 5% chunk check |
| `scripts/04-test-restore.sh` | Non-destructive restore verification drill (checks repo integrity, extracts latest snapshot, verifies files, cleans `/tmp`) |
| `systemd/paperless-backup.service` | Systemd oneshot service (`Nice=10`, `IOSchedulingClass=idle`) |
| `systemd/paperless-backup.timer` | Nightly schedule at `03:15 AM` with 15-minute randomized delay and `Persistent=true` |
| `network/tailscale-acl.hujson` | Example Tailscale ACL restricting `tag:paperless` ports `443` and `22` to your personal account |
| `network/proxmox-firewall-notes.md` | Proxmox VM sizing, Proxmox Firewall rules, and optional `dropbear-initramfs` SSH pre-boot LUKS unlock |
| `nas/synology-dsm-checklist.md` | Synology DSM 7.2+/7.4 guide: Encrypted Btrfs share, least-privilege SFTP user, Immutable Snapshots, Hyper Backup |
| `paperless/taxonomy-and-workflows.md` | Starter Document Types, Storage Paths, Tags, macOS/iOS ingestion workflow, and printable Break-Glass Recovery Card |

---

## Quick Start (5-Phase Deployment)

### Phase 1 — Provision Encrypted Proxmox VM
1. Create a dedicated Debian 13 (`trixie`) VM (`paperless-vault`: 4 vCPUs, 4096 MiB RAM, 80 GiB NVMe disk, UEFI/OVMF, QEMU Guest Agent, Proxmox Firewall enabled) per [`network/proxmox-firewall-notes.md`](network/proxmox-firewall-notes.md).
2. During OS install, choose **Guided – use entire disk and set up encrypted LVM (LUKS)** with a Diceware passphrase stored in your password manager and physical safe.

### Phase 2 — Base Hardening & Tailscale Serve
```bash
git clone https://github.com/h00d-rat/zero-trust-paperless-vault.git
cd zero-trust-paperless-vault
sudo bash scripts/01-init-vm-security.sh
sudo tailscale up --advertise-tags=tag:paperless
```
Enable **MagicDNS** and **HTTPS Certificates** in the Tailscale Admin Console, apply [`network/tailscale-acl.hujson`](network/tailscale-acl.hujson), confirm SSH over Tailscale, and remove the temporary LAN SSH rule.

### Phase 3 — Deploy Paperless-ngx
```bash
sudo cp docker/docker-compose.yml docker/docker-compose.env.template /opt/paperless/
# Edit /opt/paperless/docker-compose.env.template and set your real PAPERLESS_URL & timezone
sudo bash scripts/02-generate-secrets.sh
cd /opt/paperless
sudo docker compose up -d
sudo docker compose exec webserver python manage.py createsuperuser
sudo tailscale serve --bg 8000
```
Open your Tailscale HTTPS URL, navigate to **My Profile**, and enable **MFA (TOTP)** immediately.

### Phase 4 — Configure Encrypted NAS Backups & Verify Restore
1. Follow [`nas/synology-dsm-checklist.md`](nas/synology-dsm-checklist.md) to create the encrypted Btrfs `paperless-backups` share, SFTP-only `paperless-svc` user, 14–30 day **Immutable Snapshots**, and nightly encrypted **Hyper Backup** offsite sync.
2. Install the backup script and systemd timer:
   ```bash
   sudo install -m 700 scripts/03-backup-to-nas.sh /usr/local/sbin/paperless-backup.sh
   sudo install -m 644 systemd/paperless-backup.service /etc/systemd/system/paperless-backup.service
   sudo install -m 644 systemd/paperless-backup.timer /etc/systemd/system/paperless-backup.timer
   sudo systemctl daemon-reload
   sudo systemctl enable --now paperless-backup.timer
   ```
3. Run a manual backup and execute the recovery drill **before** uploading real records:
   ```bash
   sudo /usr/local/sbin/paperless-backup.sh
   sudo bash scripts/04-test-restore.sh
   ```

### Phase 5 — Organize & Prepare Emergency Recovery
Configure your Document Types, Storage Paths, Tags, and mobile scanner (**Swift Paperless**) using [`paperless/taxonomy-and-workflows.md`](paperless/taxonomy-and-workflows.md), then hand-fill the printable **Break-Glass Recovery Card** and store it in a fireproof safe.

---

## Security & Secret Hygiene

- **Clone, configure locally, never commit secrets:** Real `.env` files, `backup.env`, SSH private keys, Restic passwords, and exported archives are blocked by `.gitignore` and verified on every push by **Gitleaks** in CI.
- **Separate credentials from documents:** Store live bank passwords, LUKS passphrases, Restic keys, and MFA recovery codes in a dedicated password manager (e.g., Bitwarden or 1Password) plus a physical emergency sheet—never inside Paperless-ngx itself.

## License

Released under the [MIT License](LICENSE).
