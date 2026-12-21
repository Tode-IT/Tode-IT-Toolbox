# Linux Server & Enterprise Infrastructure Monitoring (Ubuntu + Zabbix 8.0 LTS)

## Overview
This playbook documents the end-to-end deployment of **Zabbix 8.0 LTS** on **Ubuntu Server 26.04** (`ZBX-01`) for the `TodTech.local` infrastructure lab. It covers server monitoring via Zabbix Agent 2, network equipment visibility via SNMPv2c, a Service Desk operations wallboard, and modern **Microsoft 365 OAuth2 SMTP alerting** to a shared mailbox.

---

## 1. Architecture & Inventory

| Role | Hostname | IP Address | Monitoring Method |
| :--- | :--- | :--- | :--- |
| Monitoring Server | `ZBX-01` | `192.168.10.40` | Ubuntu 26.04, Zabbix 8.0 LTS, MariaDB, Apache (HTTPS) |
| Primary Domain Controller | `DC-01` | VLAN 10 | Zabbix Agent 2 (Port `10050/TCP`) |
| Secondary Infrastructure | `SRV-02` | VLAN 10 | Zabbix Agent 2 (Port `10050/TCP`) |
| Remote Access VPN | `VPN-01` | VLAN 10 | Zabbix Agent 2 (Port `10050/TCP`) |
| Remote Desktop Services | `RDS-01` | VLAN 10 | Zabbix Agent 2 (Port `10050/TCP`) |
| Enterprise PKI / ADCS | `PKI-01` | VLAN 10 | Zabbix Agent 2 (Port `10050/TCP`) |
| Edge Router / Firewall | `DrayTek Vigor2865` | `192.168.10.1` | SNMPv2c (UDP `161`) + ICMP |
| Core 24-Port Switch | `London-SW01` | `192.168.1.10` | SNMPv2c (UDP `161`) + ICMP |
| Access 8-Port Switch | `London-SW02` | `192.168.1.14` | SNMPv2c (UDP `161`) + ICMP |
| Wireless Access Point | `London-AP01` | `192.168.20.51` | SNMPv2c (UDP `161`) + ICMP |

---

## 2. Ubuntu Server & Firewall Baseline (`ZBX-01`)

1. **Hyper-V Provisioning:** Allocated static memory (disabled Dynamic Memory to prevent Linux memory-ballooning instability) and hosted VM storage on SSD.
2. **UFW Firewall Rules:** Restricted inbound traffic strictly to management, web UI, and Zabbix agent communication:
   ```bash
   sudo ufw allow 22/tcp     # SSH
   sudo ufw allow 80/tcp     # HTTP
   sudo ufw allow 443/tcp    # HTTPS (Required for Entra ID OAuth2 redirect)
   sudo ufw allow 10050/tcp  # Zabbix Agent
   sudo ufw allow 10051/tcp  # Zabbix Server Trapper
   sudo ufw enable
   ```
3. **Apache HTTPS Enablement:** Enabled self-signed SSL on Apache so Microsoft Entra ID accepts the `https://` OAuth2 redirect URI:
   ```bash
   sudo a2enmod ssl
   sudo a2ensite default-ssl
   sudo systemctl reload apache2
   ```

---

## 3. Zabbix 8.0 LTS & MariaDB Stack
* Installed **MariaDB** and created the dedicated `zabbix` database and service account (`utf8mb4` character set).
* Installed `zabbix-server-mysql`, `zabbix-frontend-php`, `zabbix-apache-conf`, `zabbix-sql-scripts`, and `zabbix-agent2`.
* Imported the initial Zabbix schema into MariaDB, configured `/etc/zabbix/zabbix_server.conf` with database credentials, and enabled services on boot:
  ```bash
  sudo systemctl enable --now zabbix-server zabbix-agent2 apache2
  ```
* Set **Administration → General → Other → Frontend URL** to `https://192.168.10.40/zabbix`.

---

## 4. Windows Server & Network Device Onboarding

### Windows Servers (`TodTech Servers`)
* Deployed **Zabbix Agent 2** across `DC-01`, `SRV-02`, `VPN-01`, `RDS-01`, and `PKI-01` using the accompanying `Deploy-ZabbixAgent2.ps1` script.
* Assigned the **`Windows by Zabbix agent`** template to all five servers and verified active/passive metric collection.

### Network Infrastructure (`TodTech Network`)
* Enabled **SNMPv2c** (read-only community string `<SNMP_COMMUNITY>`) on the DrayTek Vigor2865 and UniFi Controller.
* Configured inter-VLAN routing on the DrayTek so `ZBX-01` (`192.168.10.40`) can poll management and wireless VLANs.
* Verified SNMP reachability from `ZBX-01` prior to adding hosts:
  ```bash
  snmpwalk -v2c -c <SNMP_COMMUNITY> 192.168.1.10 1.3.6.1.2.1.1.1.0
  snmpwalk -v2c -c <SNMP_COMMUNITY> 192.168.1.14 1.3.6.1.2.1.1.1.0
  snmpwalk -v2c -c <SNMP_COMMUNITY> 192.168.20.51 1.3.6.1.2.1.1.1.0
  ```
* Added all four network devices to Zabbix using **`Generic by SNMP`** templates.

---

## 5. Operations Wallboard (`TodTech Operations`)
Built a dedicated Service Desk dashboard displaying:
* **Host Availability:** Real-time status counts across Windows Agents and SNMP network devices.
* **Active Alerts:** Live Problem feed with severity color-coding and action delivery status.
* **Server CPU & Memory:** Top-hosts utilization comparison across all five Windows servers.
* **DrayTek WAN / ICMP Latency:** Real-time response time graph for edge connectivity monitoring.

---

## 6. Microsoft 365 OAuth2 Alerting (Bypassing Basic Auth)
Because Microsoft 365 blocks legacy Basic Authentication for SMTP, alerting was configured using **OAuth2** via **Microsoft Entra ID** delivering to an M365 Shared Mailbox (`operations@<domain>`).

### A. Microsoft Entra ID App Registration
1. Created a Single-Tenant App Registration (`Zabbix-SMTP-Alerts`).
2. Configured **Web Redirect URI:**
   `https://192.168.10.40/zabbix/zabbix.php?action=oauth.authorize`
3. Generated a **Client Secret** under *Certificates & secrets*.
4. Added **Microsoft Graph → Delegated permissions:**
   * `SMTP.Send`
   * `offline_access`

### B. Zabbix Media Type (`Alerts → Media types → Email`)
* **Email provider:** `Office365` (`smtp.office365.com`, Port `587`, `STARTTLS`)
* **Authentication:** `OAuth`
* **Authorization endpoint:** `https://login.microsoftonline.com/<TENANT_ID>/oauth2/v2.0/authorize`
* **Token endpoint:** `https://login.microsoftonline.com/<TENANT_ID>/oauth2/v2.0/token`
* **Authorization parameters:**
  * `response_type` = `code`
  * `scope` = `https://outlook.office.com/SMTP.Send offline_access`
* **Token parameters:**
  * `grant_type` = `authorization_code`

### C. Trigger Action (`TodTech Network & UniFi Alerts`)
* **Conditions:** `Host group equals TodTech Network` **OR** `Host group equals TodTech Servers`
* **Operations (Problem):** Send message to `TodTech (Zabbix Administrator)` via `Email` (`operations@<domain>`).
* **Recovery Operations (Resolved):** `Notify all involved`.

---

## 7. Verification & Lessons Learned
* **End-to-End Alert Test:** Disconnected `London-AP01` from `London-SW01` for >3 minutes (exceeding Zabbix's 3x 1-minute ICMP ping failure threshold). Verified `Status: Sent` in Zabbix Action Log, confirmed **Problem** email delivery in the `Operations` shared mailbox, reconnected the AP, and confirmed **Resolved** recovery notification.
* **Key Troubleshooting Notes:**
  * *Quick reboots vs. ICMP threshold:* A 60–90 second AP reboot recovers faster than Zabbix's default 3-minute ICMP outage trigger; sustained disconnects are required to test alerting.
  * *Single-Tenant OAuth endpoints:* Single-tenant Entra ID apps require replacing `/common/` with `/<TENANT_ID>/` in both the Authorization and Token endpoint URLs.
  * ---

## 8. Server Hardening & Automated Database Backups (`ZBX-01`)

### 8.1 SSH Key Authentication & Hardening
Replaced password-based SSH access with Ed25519 key-based authentication and disabled root/password logins:

1. **Key Generation & Deployment (Admin Workstation):**
   * Generated an Ed25519 key pair (`ssh-keygen -t ed25519`) and appended the public key to `~/.ssh/authorized_keys` on `ZBX-01` (`chmod 700 ~/.ssh`, `chmod 600 ~/.ssh/authorized_keys`).
2. **Enforce Key-Only SSH (`ZBX-01`):**
   * Created `/etc/ssh/sshd_config.d/01-hardening.conf` (prefixed with `01-` so OpenSSH reads it *before* Ubuntu's default `50-cloud-init.conf`, since OpenSSH applies the first matching directive):
     ```bash
     PasswordAuthentication no
     KbdInteractiveAuthentication no
     PermitRootLogin no
     PubkeyAuthentication yes
     ```
   * Validated syntax and reloaded SSH:
     ```bash
     sudo sshd -t && sudo systemctl reload ssh
     ```
   * Verified active effective settings:
     ```bash
     sudo sshd -T | grep -E "passwordauthentication|permitrootlogin"
     # Expected: both return 'no'
     ```

### 8.2 Automated Nightly MariaDB Backups (`Bash` + `cron`)
* Created `/var/backups/zabbix` to store compressed database dumps.
* Deployed `/usr/local/bin/backup-zabbix-db.sh` (see `Linux/backup-zabbix-db.sh`) using `mysqldump --single-transaction` and `gzip`, with automatic 7-day retention cleanup.
* Scheduled nightly execution at **02:00 AM** in root's `crontab`:
  ```bash
  0 2 * * * /usr/local/bin/backup-zabbix-db.sh
  ```
* Verified manual execution produced a valid compressed `.sql.gz` archive and confirmed the schedule with `sudo crontab -l`.

### 8.3 Database Restore Procedure
To recover the Zabbix database from a nightly backup:
```bash
sudo systemctl stop zabbix-server
gunzip < /var/backups/zabbix/zabbix_db_<YYYY-MM-DD_HH-MM>.sql.gz | sudo mysql zabbix
sudo systemctl start zabbix-server
```
