# 🛠️ Tode's IT Infrastructure & Automation Toolbox

This is my personal collection of production-style playbooks, PowerShell/Batch scripts, and troubleshooting guides used for daily IT operations and my home infrastructure lab (`TodTech.local`). I'm building this out as I work through my certifications and automate real-world sysadmin workflows.

---

## 📂 What's Inside

* **[Active Directory](./Active-Directory)** – User/group management scripts, inactive computer audits, and GPO playbooks.
* **[Windows Server](./Windows-Server)** – Core infrastructure playbooks covering Domain Controllers (`DC-01` / `SRV-02`), ADCS/PKI, Remote Access VPN, RDS, and enterprise file shares.
* **[M365 & Exchange](./M365)** – Hybrid Identity playbooks, mailbox permissions, calendar management, forwarding/transport rules, and Autopilot syntax.
* **[Windows Desktop](./Windows-Desktop)** – Silent app deployments (`.msi` / `.exe`), Autopilot hardware hashes, M365 auth resets, and OS fixes.
* **[Networking](./Networking)** – UniFi Controller setup, VLAN segmentation, and guest Wi-Fi isolation playbooks.
* **[Backup & DR](./Backup-and-DR)** – Veeam Backup & Replication disaster recovery playbooks.
* **[Linux](./Linux)** – Ubuntu Server administration, Zabbix 8.0 LTS monitoring, SNMP network visibility, and Microsoft Entra OAuth2 alerting.
* **[CMD](./CMD)** – Legacy batch utilities for quick Windows desktop and server troubleshooting.

---

I'm constantly updating this repo as I build new lab phases and find better ways to handle tickets. If you're here from my CV or LinkedIn, feel free to explore—and if you're another IT tech, use whatever helps you.

> **Note:** Most scripts are built for quick troubleshooting and automation. Always test in a non-production environment before running on live servers!
