# Veeam Backup & Replication (`v13.2`) Enterprise Backup & DR Playbook

## 1. Infrastructure & Architecture Overview
This environment runs Veeam Backup & Replication v13.2 (Community Edition) on the physical Hyper-V host (`TODTECH`), isolated from the production `TodTech.local` Active Directory domain to protect the backup plane from domain-wide compromise.

| Component | Configuration / Value | Operational Purpose |
| :--- | :--- | :--- |
| **Backup Server** | `TODTECH` (Standalone Workgroup) | Workgroup isolation prevents compromised AD credentials from accessing the backup server. |
| **Primary Repository** | `Local-USB-4TB` (`D:\VeeamBackups`) | 3.63 TB external USB repository storing agent backups, recovery ISOs, and encrypted config backups. |
| **Network Segmentation** | `192.168.1.0/24` (Host) ↔ `192.168.10.0/24` (Servers) / `192.168.20.0/24` (Clients) | Cross-subnet SMB and WMI firewall rules enabled for Veeam Agent deployment and management. |
| **Authentication Standard** | NetBIOS (`TODTECH\TodTech`, `TODTECH\Administrator`) + FQDN (`TodTech.local`) | Resolves NTLM UPN lookup failures from the workgroup host. |
| **Self-Protection** | Encrypted Configuration Backup (`.bco`) | Daily at `10:00`, retaining `10` restore points in `D:\VeeamBackups\VeeamConfigBackup\TODTECH\`. AES-256 enabled to include saved credentials and encryption keys. |

---

## 2. Production Backup Job Matrix

| Job Name | Target Host & IP | Backup Mode & Features | Repository | Verified Restore Drill |
| :--- | :--- | :--- | :--- | :--- |
| **`BKP-DC01-AppAware`** | `DC-01.TodTech.local` (`192.168.10.10`) | Entire Computer + VSS Application-Aware Processing (`ntds.dit`) | `Local-USB-4TB` | Granular AD User Restore (`Finance Junior`) |
| **`BKP-SRV02-VolEncrypt`** | `SRV-02.TodTech.local` (`192.168.10.20`) | Volume-Level + AES-256 Backup File Encryption | `Local-USB-4TB` | Encrypted Alternate-Location File Restore (`Copy to`) |
| **`BKP-PKI01-GFS`** | `PKI-01.TodTech.local` (`192.168.10.15`) | Entire Computer + Weekly/Monthly GFS Archiving | `Local-USB-4TB` | Full Bare-Metal Recovery (`PKI-01-BMR-TEST`) |
| **`BKP-FINPC01-Files`** | `FIN-PC01` (`192.168.20.52`) | Workstation Policy + File-Level Backup | `Local-USB-4TB` | In-Place Overwrite File Restore |

---

## 3. Disk Restore & Action Decision Matrix

### Restore Methods

| Console Option | What It Does | When to Use (3rd-Line Scenario) |
| :--- | :--- | :--- |
| **Instant recovery...** | Boots the backed-up machine directly from the compressed `.vbk` file as a live Hyper-V/VMware VM in minutes. | **P1 Outage:** Critical server is down and needs to be online immediately; migrate storage back to production in the background. |
| **Restore entire VM** | Converts the backup into a full VM and copies all data to production storage before powering on. | **P2V or Full Rebuild:** Permanently moving a dead physical server to Hyper-V or rebuilding a wiped VM on a new host. |
| **Restore volumes...** | Overwrites a specific drive/partition (e.g., `D:\`) on a live machine without touching the OS drive. | **Corrupted Data Drive:** OS boots normally, but a secondary data volume was corrupted or encrypted. |
| **Export content as virtual disks...** | Extracts backup data into standalone `.vhdx` or `.vmdk` files without registering a VM. | **Manual Attachment:** Mounting an old data disk to another VM for forensic inspection or bulk extraction. |
| **Publish disks...** | Mounts backup disks onto `TODTECH` or a target server as read-only drives without copying data. | **Offline Scanning:** Running third-party forensic tools or malware scanners against a backup before restoring. |
| **Restore guest files...** | Opens **Veeam Backup Browser** to restore or extract individual files and folders. | **Accidental Deletion:** Recovering user files, network share data, or individual configuration files. |
| **Restore application items** | Launches **Veeam Explorers** (AD, SQL, Exchange, SharePoint, Oracle) for object-level recovery. | **Granular App Recovery:** Restoring a deleted AD user/GPO, SQL table, or mailbox without rolling back the entire server. |

### Backup Actions & Recovery Prep

| Console Option | What It Does | When to Use |
| :--- | :--- | :--- |
| **Export backup...** | Merges a full + incremental chain into a single standalone `.vbk` file. | Long-term archiving, legal hold, or moving a point-in-time snapshot to cold storage. |
| **Scan backup...** | Mounts a restore point and scans it with antivirus (e.g., Windows Defender) and YARA rules. | **Post-Ransomware Clean Room:** Verifying a restore point is malware-free before restoring to production. |
| **Create recovery token...** | Generates a temporary, one-time authentication code. | **Secure BMR:** Authenticating a bare-metal machine to `TODTECH` without exposing the Veeam administrator password. |
| **Create recovery media...** | Generates a bootable WinRE `.iso` containing the server's hardware and network drivers. | **BMR Prep:** Pre-staging bootable media for physical servers or bare-metal Hyper-V rebuilds. |
| **Remove from** | Removes metadata from **Configuration** (keeps files) or **Delete from disk** (erases `.vbk`/`.vib`). | Server decommissioning or reclaiming repository capacity. |
| **Properties** | Displays restore points, file sizes, deduplication/compression ratios, and encryption status. | Storage auditing and backup chain health verification. |

---

## 4. Recovery Standard Operating Procedures (Runbooks)

### Runbook A: File-Level Restore (In-Place & Alternate Location)
1. Go to **Home** -> **Backups** -> **Disk**, expand the target job (`BKP-FINPC01-Files` or `BKP-SRV02-VolEncrypt`), right-click the machine, and select **Restore guest files** -> **Microsoft Windows...**.
2. Select the restore point, enter an audit reason, and click **Browse** to open **Veeam Backup Browser**.
3. Select the target file/folder and choose the action:
   * **Restore -> Overwrite / Keep:** Restores directly to the original path on the live machine.
   * **Copy to:** Extracts the file to `TODTECH` (e.g., `C:\Temp`) or an alternate share without touching the live machine.
   * **Restore to:** Restores to a different managed machine or alternate path.
4. Verify **`Success: 1`** and **`Errors: 0`**, then close **Veeam Backup Browser** to cleanly unmount the restore point.

> **Encryption Note:** `TODTECH` caches the AES-256 key locally and unlocks `BKP-SRV02-VolEncrypt` automatically. In a total host loss where `Local-USB-4TB` is mounted on a new server or opened with Veeam's standalone **Extract Utility**, the exact AES-256 password stored in an external password manager is required.

---

### Runbook B: Granular Active Directory Object Restore (`DC-01`)
1. Go to **Home** -> **Backups** -> **Disk**, expand **`BKP-DC01-AppAware`**, right-click **`DC-01.TodTech.local`**, and select **Restore application items** -> **Microsoft Active Directory objects...**.
2. Select the restore point, enter an audit reason, and click **Finish** to launch **Veeam Explorer for Microsoft Active Directory**.
3. Locate the deleted object in the `TodTech.local` tree (e.g., `_TodTech_Corp\Users\Finance`).
4. Right-click the object and select **Restore to...** *(Do **not** use the quick "Restore to TodTech.local" option—the workgroup host cannot resolve `TodTech.local` via DNS and will fail with `The LDAP server is unavailable`)*.
5. Enter **`192.168.10.10`** (port **`389`**) as the Domain Controller, authenticate with **`TODTECH\TodTech`** (or **`TODTECH\Administrator`**), and click **Next**.
6. Keep default restore options (restoring SID, attributes, password, and enabled state) and click **Restore**.
7. **Verify:** Press `F5` in **ADUC** on `DC-01` and confirm the object and its **Member Of** groups are intact. Close Veeam Explorer to unmount `ntds.dit`.

---

### Runbook C: Bare-Metal Recovery (BMR) (`PKI-01`)
1. **Generate Recovery Media:** Expand **`BKP-PKI01-GFS`**, right-click **`PKI-01.TodTech.local`**, select **Create recovery media...**, and save as `D:\VeeamBackups\VeeamRecoveryMedia_PKI-01_TodTech_local.iso`.
2. **Generate Recovery Token:** Right-click **`PKI-01.TodTech.local`**, select **Create recovery token...**, and copy the one-time token.
3. **Provision Blank VM (Hyper-V):** Match source **Generation** (Gen 2), assign `2048 MB` RAM, attach a blank `.vhdx` on a drive with 30–40+ GB free, connect to the target Virtual Switch, mount the Recovery ISO, and set **DVD Drive** first in **Firmware**.
4. **Boot & Avoid IP Conflict:** Boot into **Veeam Recovery Media**, click **Bare Metal Recovery** -> **Network storage**. Open **Configure network settings** and change the pre-loaded IP (`192.168.10.15`) to an unused temporary IP (e.g., **`192.168.10.99`**) if the live server is still online.
5. **Connect & Restore:** Select **Veeam backup repository**, enter `TODTECH`'s IP (port **`10001`**), and authenticate with the **Recovery Token**. Select **`BKP-PKI01-GFS`** -> **`PKI-01.TodTech.local`**, choose **Entire computer**, and click **Restore**.
6. **Isolate & Boot:** At 100% completion, **before rebooting**:
   * Set **Network Adapter** to **Not connected** (if testing alongside live `PKI-01`).
   * Set **DVD Drive** to **None** (eject ISO).
   * Move **Hard Drive / Windows Boot Manager** to the top of **Firmware** boot order.
7. **Verify & Clean Up:** Boot to the Windows Server login screen to confirm recovery. For drills, delete the test VM and its `.vhdx` file afterward to reclaim disk space.

---

## 5. Security & Compliance Baseline

### Passed Controls
* Backup server (`TODTECH`) is isolated from the production `TodTech.local` domain.
* Configuration backup is enabled, scheduled daily, and encrypted with AES-256.
* Windows Firewall is enabled, SMBv1 is disabled, WDigest caching is disabled, and Veeam is on the latest build.

### Lab Exceptions vs. Production Hardening Roadmap

| Finding | Lab Status | Production Requirement |
| :--- | :--- | :--- |
| **3-2-1 Rule & Immutability** | Single local USB repository (`Local-USB-4TB`) | Add an offsite copy to a **Linux Hardened Repository** (XFS immutability) or immutable S3/Wasabi object storage. |
| **Config Backup Location** | Stored on USB attached to `TODTECH` | Replicate `.bco` files to an offsite/cloud repository. |
| **Windows OS Hardening (KB4525)** | Default to preserve Hyper-V host management | Apply Veeam **KB4525** hardening script (disable LLMNR, NetBIOS, WinRM, WSH, RDP) on dedicated backup servers. |
| **Console MFA & Alerts** | Optional in lab | Enable **MFA** (`≡` -> **Users and Roles**) and configure SMTP alerts for job failures. |
| **Password Loss Protection** | N/A (Community Edition) | Deploy Veeam Backup Enterprise Manager in licensed production for key escrow. |

---

## 6. Troubleshooting Quick-Reference

| Symptom / Error | Root Cause | Resolution |
| :--- | :--- | :--- |
| **`The LDAP server is unavailable`** in Veeam Explorer for AD | `TODTECH` is a workgroup host and cannot resolve `TodTech.local` via DNS. | Use **Restore to...** and target `DC-01` by IP (`192.168.10.10`, port `389`). |
| **Hyper-V Error `0x80070070`** (*Not enough space on the disk*) | `C:` drive cannot reserve a temporary memory file for the VM's RAM allocation. | Lower VM RAM (`2048 MB`), power off unused VMs, and store test `.vhdx` files on `D:`. |
| **BMR VM boots back into Recovery Media** after restore | Recovery ISO is still mounted and DVD Drive is first in Firmware boot order. | Power off VM, set **DVD Drive** to **None**, and move **Hard Drive** to the top of **Firmware**. |
| **IP / AD conflict during BMR drill** | Recovery Media pre-loads the original static IP (`192.168.10.15`). | Set a temporary IP (`192.168.10.99`) in WinRE during restore, and disconnect the NIC before booting Windows. |
