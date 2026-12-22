# 01 — UPN Suffix, Microsoft Entra Connect & Hybrid Entra ID Join

[← Back to Repository Index](../../README.md)

This playbook documents how to prepare an on-premises Active Directory domain (`TodTech.local`) for Microsoft 365 synchronization, deploy **Microsoft Entra Connect Sync** with least-privilege OU filtering, and configure **Microsoft Entra Hybrid Join** from scratch.

---

## Architecture Overview

```mermaid
flowchart LR
    AD["On-Premises AD<br/>(DC-01 / TodTech.local)"] -->|Entra Connect Sync<br/>PHS + OU Filtering| EID["Microsoft Entra ID<br/>(digitalstormmarketing.co.uk)"]
    AD -->|SCP + Kerberos| PC["Domain Workstation<br/>(FIN-PC01 / IT-PC01)"]
    PC -->|Automatic-Device-Join<br/>& Primary Refresh Token| EID
```

---

## Prerequisites

* **On-Premises:** Windows Server 2022 Domain Controller (`DC-01`) running `TodTech.local` with TLS 1.2 and .NET Framework 4.7.2+.
* **Cloud:** Verified custom domain (`digitalstormmarketing.co.uk`) in Microsoft 365 Admin Center (`Settings → Domains`).
* **Accounts:** On-premises Enterprise Admin (`TODTECH\Administrator`) and a cloud-only Global or Hybrid Identity Administrator (`@*.onmicrosoft.com`).

---

## Step 1: Add a Routable Alternative UPN Suffix

Because `.local` is non-routable, users must have a UPN matching the verified Microsoft 365 domain before syncing.

1. On `DC-01`, press `Win + R`, run `domain.msc` (**Active Directory Domains and Trusts**).
2. Right-click **Active Directory Domains and Trusts** → **Properties**.
3. Under **Alternative UPN suffixes**, add `digitalstormmarketing.co.uk` → **Add** → **Apply** → **OK**.
4. Bulk-update user UPNs in the corporate OU using PowerShell (Run as Administrator):

```powershell
$OldSuffix = "TodTech.local"
$NewSuffix = "digitalstormmarketing.co.uk"
$OU = "OU=Users,OU=_TodTech_Corp,DC=TodTech,DC=local"

Get-ADUser -Filter "UserPrincipalName -like '*@$OldSuffix'" -SearchBase $OU | ForEach-Object {
    $NewUPN = $_.UserPrincipalName.Replace($OldSuffix, $NewSuffix)
    Set-ADUser $_ -UserPrincipalName $NewUPN
}

# Verify updated UPNs
Get-ADUser -Filter * -SearchBase $OU | Select-Object Name, UserPrincipalName
```

---

## Step 2: Install Microsoft Entra Connect Sync (Custom)

1. Download the latest `AzureADConnect.msi` from **Microsoft Entra admin center** → **Entra Connect** → **Connect Sync**.
2. Launch the installer on `DC-01`, accept the license terms, and select **Customize** (avoid *Express Settings* so OU filtering can be applied).
3. Leave optional component checkboxes blank (installs SQL Express LocalDB automatically) and click **Install**.
4. **User sign-in:** Select **Password Hash Synchronization (PHS)** and check **Enable single sign-on**.
5. **Connect to Microsoft Entra ID:** Sign in with your cloud Global/Hybrid Identity Administrator account.
6. **Connect your directories:** Click **Add Directory** next to `TodTech.local` → **Create new AD account** → enter Enterprise Admin credentials.
7. **Microsoft Entra sign-in configuration:** Confirm `digitalstormmarketing.co.uk` shows **Verified** and `userPrincipalName` is selected.
8. **Domain and OU filtering:** Select **Sync selected domains and OUs** → check only `Users`, `Groups`, and `Workstations` under `_TodTech_Corp` (exclude `_TodTech_Admins` and `Servers`).
9. **Optional features:** Check **Password writeback** (leave *Group writeback* unchecked unless running Exchange Hybrid).
10. **Enable single sign-on:** Enter Enterprise Admin credentials to create the `AZUREADSSOACC` computer account.
11. Click **Install** with **Start the synchronization process when configuration completes** checked.

> [!NOTE]
> **Service Accounts Created Automatically:** Your Enterprise Admin credentials are only used once during the wizard. Entra Connect automatically creates least-privilege service accounts: `MSOL_xxxxxxxx` (AD DS Connector) and `AAD_xxxxxxxx` (Sync Service) in on-prem AD, plus `Sync_DC-01_xxxxxxxx` (Directory Synchronization Accounts role) in Entra ID.

---

## Step 3: Configure Hybrid Entra ID Join (From Scratch — SCP)

To allow domain-joined Windows 10/11 workstations to automatically register in Microsoft Entra ID, configure the **Service Connection Point (SCP)** in Active Directory.

> [!IMPORTANT]
> If you are rebuilding a domain from scratch, do not skip this step. Without the SCP written to AD's Configuration partition, domain-joined workstations will not know which Entra ID tenant to join.

1. Open **Microsoft Entra Connect** on `DC-01` → **Configure** → **Configure device options** → **Next**.
2. Sign in with your M365 Global/Hybrid Identity Administrator account.
3. Select **Configure Microsoft Entra hybrid join** → **Next**.
4. Check **Windows 10 or later domain-joined devices** → **Next**.
5. On **SCP configuration**, check `TodTech.local`, set **Authentication Service** to **Microsoft Entra ID**, and click **Add** to enter Enterprise Admin credentials.
6. Click **Next** → **Configure** → **Exit**.
7. Force a delta sync on `DC-01` and reboot a domain workstation (`FIN-PC01` or `IT-PC01`):

```powershell
Start-ADSyncSyncCycle -PolicyType Delta
```

---

## Step 4: Verification

Run `dsregcmd /status` on a domain workstation (`FIN-PC01`) and check **Entra admin center → Devices → All devices**.

* **Portal Verification:** Device appears with Join type **Microsoft Entra hybrid joined** and a populated **Registered** timestamp (not *Pending*).
* **Local Verification:** Confirm `AzureAdJoined : YES`, `DomainJoined : YES`, and `DeviceAuthStatus : SUCCESS`.

<details>
<summary>Sample Verified Output (dsregcmd /status on FIN-PC01)</summary>

```text
+----------------------------------------------------------------------+
| Device State                                                         |
+----------------------------------------------------------------------+

             AzureAdJoined : YES
          EnterpriseJoined : NO
              DomainJoined : YES
                DomainName : TODTECH
           Virtual Desktop : NOT SET
               Device Name : FIN-PC01.TodTech.local

+----------------------------------------------------------------------+
| Device Details                                                       |
+----------------------------------------------------------------------+

              TpmProtected : YES
          DeviceAuthStatus : SUCCESS
```

</details>

---

## Reference: Hybrid Entra ID Join vs. Cloud-Native Entra ID Join

| Feature | Hybrid Entra ID Joined | Cloud-Native Entra ID Joined |
| :--- | :--- | :--- |
| **Directory Membership** | On-prem AD (`TodTech.local`) + Microsoft Entra ID | Microsoft Entra ID only (no on-prem AD) |
| **Primary Management** | Group Policy (GPO) + optional Intune co-management | Microsoft Intune (cloud-native MDM) |
| **DC Line of Sight** | Required for domain join and GPO refreshes | Not required (internet-only deployment) |
| **`dsregcmd /status`** | `AzureAdJoined : YES` / `DomainJoined : YES` | `AzureAdJoined : YES` / `DomainJoined : NO` |
| **Best Use Case** | Existing on-prem AD environments transitioning to cloud | Modern Autopilot deployments & remote staff |

---

**Next Playbook:** [02 — Password Hash Sync, Seamless SSO & SSPR with Writeback →](./02-PHS-Seamless-SSO-and-SSPR.md)
