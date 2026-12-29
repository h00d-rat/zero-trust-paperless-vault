# Synology NAS (DSM 7.2+ / 7.4) Backup Setup Checklist

Configures a Synology NAS (e.g., DS1522+ with Btrfs) as a **least-privilege, encrypted, immutable** backup destination for your Paperless-ngx vault, plus automated offsite 3-2-1 replication.

---

## 1. Create an Encrypted Shared Folder
1. Open **Control Panel → Shared Folder → Create → Create Shared Folder**.
2. Name: `paperless-backups`
3. Location: Choose a **Btrfs** volume (required for Immutable Snapshots).
4. Check **Hide this shared folder in "My Network Places"** and **Hide sub-folders and files from users without permissions**.
5. Check **Encrypt this shared folder** and enter a strong encryption key (or rely on DSM Volume Encryption if your volume is already encrypted).
   - **Save the downloaded `.key` file and passphrase** in your password manager and physical safe.
6. Enable **Data checksum for advanced data integrity** (protects against silent bit rot).

---

## 2. Create a Least-Privilege SFTP Backup User
1. Open **Control Panel → User & Group → Create**.
2. Name: `paperless-svc`, generate a strong random password (authentication will use an Ed25519 SSH key, not this password).
3. **Permissions:**
   - Grant **Read/Write** ONLY to `paperless-backups`.
   - Set **No access** on every other shared folder.
4. **Applications:**
   - **Allow** SFTP only.
   - **Deny** DSM, File Station, SMB, WebDAV, and all other apps.
5. Enable SFTP if not already enabled: **Control Panel → File Services → FTP → SFTP → Enable SFTP service**.
6. Enable User Home Service if needed for SSH keys (**Control Panel → User & Group → Advanced → Enable user home service**), then install the VM's SSH public key (`id_ed25519_nas.pub`) into:
   ```text
   /var/services/homes/paperless-svc/.ssh/authorized_keys
   ```
   Ensure strict permissions via SSH on the NAS:
   ```bash
   chmod 700 /var/services/homes/paperless-svc/.ssh
   chmod 600 /var/services/homes/paperless-svc/.ssh/authorized_keys
   chown -R paperless-svc:users /var/services/homes/paperless-svc/.ssh
   ```

> **Important Synology SFTP Path Note:**  
> Over Synology SFTP, shared folders are rooted directly at `/<ShareName>` (e.g., `/paperless-backups/restic`), **NOT** `/volume1/paperless-backups/restic`.

---

## 3. Initialize the Restic Repository from the Paperless VM
On the Proxmox Paperless VM:
1. Create a dedicated backup SSH key:
   ```bash
   sudo ssh-keygen -t ed25519 -f /etc/paperless-backup/id_ed25519_nas -N "" -C "paperless-vm-to-nas"
   ```
2. Pin the NAS's SSH host key so automated runs never prompt:
   ```bash
   sudo ssh-keyscan -H <NAS_IP> | sudo tee -a /root/.ssh/known_hosts
   ```
3. Create `/etc/paperless-backup/backup.env` (`chmod 600`):
   ```env
   NAS_HOST="192.168.1.XXX"
   NAS_SFTP_USER="paperless-svc"
   NAS_SFTP_PORT="22"
   NAS_RESTIC_PATH="/paperless-backups/restic"
   SSH_KEY="/etc/paperless-backup/id_ed25519_nas"
   RESTIC_PASSWORD_FILE="/etc/paperless-backup/restic.password"
   ```
4. Initialize the encrypted Restic repository once:
   ```bash
   sudo bash -c '
     source /etc/paperless-backup/backup.env
     export RESTIC_REPOSITORY="sftp:${NAS_SFTP_USER}@${NAS_HOST}:${NAS_RESTIC_PATH}"
     export RESTIC_PASSWORD_FILE
     restic -o "sftp.command=ssh -p ${NAS_SFTP_PORT} -i ${SSH_KEY} -o BatchMode=yes -o StrictHostKeyChecking=yes ${NAS_SFTP_USER}@${NAS_HOST} -s sftp" init
   '
   ```

---

## 4. Enable Immutable Btrfs Snapshots (Ransomware Protection)
1. Install/open **Snapshot Replication** from DSM Package Center.
2. Go to **Snapshots → Shared Folder → `paperless-backups` → Settings**.
3. **Schedule:** Daily at `04:30 AM` (after the 03:15 AM Restic push finishes).
4. **Retention:** Enable smart retention (e.g., 14 daily, 8 weekly, 12 monthly).
5. **Immutable Snapshots:** Enable and set a protection period of **14 to 30 days**.
   - Even if the Paperless VM or `paperless-svc` account were compromised, immutable snapshots **cannot be deleted or altered** until the WORM lock expires.

---

## 5. Offsite Cloud Copy via Hyper Backup (Completing 3-2-1)
1. Open **Hyper Backup → Create → Folders and Packages**.
2. Select an offsite cloud destination:
   - **Backblaze B2** (S3-compatible, inexpensive for 10–100 GB, supports Object Lock)
   - **Synology C2 Storage** (native DSM integration with client-side encryption)
   - **Cloudflare R2** or **Wasabi** (S3-compatible alternatives)
3. Select the `paperless-backups` shared folder.
4. **Enable client-side encryption** in Hyper Backup (double-layer encryption on top of Restic) and save the `.pem` recovery key in your password manager and physical safe.
5. Schedule nightly at `05:00 AM` and enable weekly **Integrity Check**.
