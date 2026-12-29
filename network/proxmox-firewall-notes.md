# Proxmox VM Specs, Firewall Rules & LUKS Unlock Guide

Reference VM specification for a small Proxmox VE host (for example, a quad-core Intel N150 mini-PC with 16 GB RAM and NVMe storage) isolating Paperless-ngx from other homelab workloads.

---

## 1. Recommended VM Settings (Create VM Wizard)

- **Name:** `paperless-vault`
- **OS:** Debian 13 (`trixie`) netinst ISO
- **System:**
  - Machine: `q35`
  - BIOS: `OVMF (UEFI)` (add EFI disk on `local-lvm`, pre-enroll keys enabled)
  - SCSI Controller: `VirtIO SCSI single`
  - Qemu Agent: **Checked**
- **Disks:**
  - Storage: `local-lvm` (NVMe)
  - Disk size: `80 GiB` (ample headroom for tens of thousands of PDFs + OCR + PostgreSQL; easily expanded later)
  - Discard: **Checked**
  - SSD emulation: **Checked**
- **CPU:** `4` cores, Type: `host`
- **Memory:** `4096 MiB`, Ballooning: unchecked (keeps PostgreSQL & OCR memory behavior predictable)
- **Network:** Primary LAN bridge (e.g. `vmbr0`), Model: `VirtIO (paravirtualized)`, **Firewall: Checked**

### During Debian 13 Installer
- **Partitioning method:** Select **Guided – use entire disk and set up encrypted LVM (LUKS)**.
- Use a strong 5–6 word Diceware passphrase (save it in your password manager and physical safe).
- **Software selection:** Uncheck all desktop environments; keep ONLY **SSH server** and **standard system utilities**.

---

## 2. Proxmox Firewall Rules (Defense-in-Depth)

Enable the firewall at **Datacenter → Firewall → Options** (ensure you have a rule allowing Proxmox Web UI `8006` and SSH `22` from your admin workstation/subnet BEFORE turning on the Datacenter firewall), then configure the VM's **Firewall**:

- **Options:**
  - Firewall: `Yes`
  - Input Policy: `DROP`
  - Output Policy: `ACCEPT`
- **Rules:**
  1. `IN` | `ACCEPT` | Protocol `udp` | Dest Port `41641` *(optional: direct Tailscale WireGuard peer connections on LAN)*
  2. `IN` | `ACCEPT` | Protocol `tcp` | Source `<ADMIN_WORKSTATION_OR_SUBNET>` | Dest Port `22` *(only needed until Tailscale SSH is confirmed working; disable afterward for maximum isolation)*

All other inbound LAN traffic (including port `8000`) is blocked at both the hypervisor level and inside the VM.

---

## 3. Unlocking LUKS After a Reboot

Because the VM disk is encrypted, a host reboot or power outage will pause the VM at the LUKS passphrase prompt until unlocked.

- **Option A (Simplest — No Extra Packages):** Open the Proxmox Web UI → click `paperless-vault` → **Console** → type your LUKS passphrase.
- **Option B (Optional — Unlock Over SSH via `dropbear-initramfs`):**
  If you prefer unlocking remotely via SSH without opening the Proxmox UI:
  1. Inside the VM:
     ```bash
     sudo apt-get update && sudo apt-get install -y dropbear-initramfs
     ```
  2. Add your workstation's SSH public key to `/etc/dropbear/initramfs/authorized_keys`.
  3. Edit `/etc/dropbear/initramfs/dropbear.conf` and add:
     ```text
     DROPBEAR_OPTIONS="-I 180 -j -k -p 2222 -s -c cryptroot-unlock"
     ```
  4. Rebuild initramfs:
     ```bash
     sudo update-initramfs -u
     ```
  5. After a reboot, unlock from your workstation with:
     ```bash
     ssh -p 2222 root@<vm-lan-ip>
     ```
  *(If you enable port `2222`, allow `tcp/2222` strictly from your admin workstation's LAN IP in the Proxmox VM Firewall.)*
