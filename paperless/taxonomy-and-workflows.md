# Paperless-ngx Personal Vault Taxonomy & Emergency Binder

A clean taxonomy turns Paperless-ngx into an instant personal search engine while keeping exported archives self-explanatory if you ever browse them outside Paperless.

---

## 1. Document Types
Create these under **Manage → Document Types**:

- `Identity & Legal` *(passport, driver's license, birth certificate, SSN card, will, POA)*
- `Bank Statement` *(checking, savings, credit card, wire confirmations)*
- `Investment & Retirement` *(401k, IRA, brokerage statements, beneficiary confirmations)*
- `Tax Return` *(federal/state returns, W-2, 1099, property tax bills)*
- `Insurance Policy` *(home, auto, health, dental, life declarations & renewal notices)*
- `Insurance Claim` *(EOBs, claim correspondence, adjuster reports)*
- `Medical Record` *(visit summaries, discharge papers, surgical notes, immunizations)*
- `Lab Result` *(blood panels, imaging reports, prescriptions)*
- `Property & Home` *(deed, mortgage, HOA, home inspection, major repairs, warranties)*
- `Receipt & Asset` *(high-value purchase receipts, serial numbers for insurance)*

---

## 2. Storage Paths
Create these under **Manage → Storage Paths** so on-disk and exported files remain neatly organized:

| Name | Path Template |
| :--- | :--- |
| `01 Identity & Legal` | `01_Identity_and_Legal/{{ created_year }}-{{ created_month }}-{{ created_day }}_{{ title }}` |
| `02 Banking & Finance` | `02_Banking_and_Finance/{{ correspondent }}/{{ created_year }}/{{ created_year }}-{{ created_month }}-{{ created_day }}_{{ title }}` |
| `03 Insurance` | `03_Insurance/{{ correspondent }}/{{ created_year }}/{{ created_year }}-{{ created_month }}-{{ created_day }}_{{ title }}` |
| `04 Medical & Health` | `04_Medical_and_Health/{{ created_year }}/{{ created_year }}-{{ created_month }}-{{ created_day }}_{{ correspondent }}_{{ title }}` |
| `05 Property & Home` | `05_Property_and_Home/{{ created_year }}/{{ created_year }}-{{ created_month }}-{{ created_day }}_{{ title }}` |
| `06 Taxes` | `06_Taxes/{{ created_year }}/{{ created_year }}-{{ created_month }}-{{ created_day }}_{{ title }}` |

---

## 3. Tags (Keep Them High-Signal)
Create these under **Manage → Tags**:

- `inbox` *(assign automatically to newly uploaded documents via Workflow so nothing slips through unreviewed)*
- `critical` *(vital records needed immediately in a fire, theft, or emergency)*
- `emergency-binder` *(current medical summary, active insurance policies, key contacts)*
- `active-policy` *(remove from superseded policy renewals so the current policy is always one click away)*
- `home-insurance`, `auto-insurance`, `health-insurance`, `life-insurance`
- `medical-summary` *(a single up-to-date summary listing allergies, medications, blood type, and doctors)*
- `tax-2025`, `tax-2026` *(rolling annual tax tags)*

---

## 4. Ingestion Workflows (Desktop & Mobile)
- **Web UI (Desktop Browser):** Bookmark `https://paperless.<your-tailnet>.ts.net` and drag-and-drop downloaded bank statements, EOBs, and insurance PDFs directly into the browser.
- **Mobile Scanning (iOS / Android):** Connect **Swift Paperless** (iOS/macOS) or **Paperless Mobile** (iOS/Android) to your Tailscale HTTPS URL to scan paper bills, letters, and medical forms directly with automatic cropping and OCR.
- **Keep Passwords Separate:** Never store live banking logins, PINs, or vault decryption keys inside Paperless documents. Keep those strictly in a dedicated password manager (Bitwarden / 1Password).

---

## 5. Physical Break-Glass Recovery Card (Print & Store in Fireproof Safe)

Fill this out **by hand** (never store populated secrets in plain text) and keep it sealed in a fireproof home safe or bank safe-deposit box:

```text
========================================================================
               PERSONAL DOCUMENT VAULT — RECOVERY CARD
========================================================================
Vault URL (Tailscale):     https://paperless.__________________.ts.net
Hypervisor Host / VM:      ______________________ / paperless-vault
Backup NAS / Share:        ______________________ / paperless-backups
Offsite Backup Provider:   ____________________________________________

1. VM LUKS Disk Encryption Passphrase:
   ____________________________________________________________________

2. Paperless-ngx Admin Login & MFA Recovery Codes:
   User: ________________________  Pass: ______________________________
   MFA Recovery Codes: ________________________________________________

3. Restic Backup Encryption Password (/etc/paperless-backup/restic.password):
   ____________________________________________________________________

4. NAS Encrypted Share Key / Offsite Backup Key Location:
   ____________________________________________________________________

How to recover documents even WITHOUT Paperless-ngx:
  Use Restic with password #3 against the NAS (/paperless-backups/restic)
  or offsite backup to restore /opt/paperless/export/ — all PDFs are
  stored in standard human-readable folders.
========================================================================
```
