# Remote Desktop Services (RDS) & RemoteApp Playbook

## Overview
This playbook documents the deployment of a standard session-based **Remote Desktop Services (RDS)** environment in the `TodTech.local` Active Directory lab. The goal is to centrally host business applications (such as **GnuCash** for Finance) on a dedicated server, secure the web portal and RDP handshakes with an internal PKI SAN certificate, and enforce least-privilege access via Active Directory security groups—accessible both on the internal LAN and remotely over the Phase 3 SSTP VPN.

---

## Architecture & Lab Specifications

| Component | Value / Configuration |
| :--- | :--- |
| **Server Hostname** | `RDS-01.TodTech.local` (Gen 2 VM, Windows Server 2022) |
| **Network / VLAN** | VLAN 10 (Servers) — `192.168.10.30` |
| **DNS A-Record** | `rds.TodTech.local` → `192.168.10.30` |
| **AD Access Group** | `TODTECH\GG_RDS_Users` (Test User: `TODTECH\Finance.user`) |
| **RDS Roles** | RD Connection Broker, RD Web Access, RD Session Host |
| **PKI Certificate** | Issued by `TodTech-PKI-01-CA` (`TodTech-WebServer` template) |
| **Certificate SANs** | `DNS=rds.TodTech.local`, `DNS=RDS-01.TodTech.local` |
| **Session Collection** | `TodTech-Workspace` |
| **Published RemoteApps** | GnuCash (`C:\Program Files (x86)\gnucash\bin\gnucash.exe`), Calculator, WordPad |
| **Test Client** | `FIN-PC01` (Tested via internal VLAN 20 and external VLAN 30 + `TodTech-VPN` SSTP) |

---

## 1. Active Directory & DNS Prerequisites (`DC-01`)

1. **Create the RDS Access Group:**
   - Open **Active Directory Users and Computers (`dsa.msc`)**.
   - Create a Global Security Group named **`GG_RDS_Users`** and add authorized test users (e.g., `Finance.user`).
2. **Create the RDS DNS A-Record:**
   - Open **DNS Manager (`dnsmgmt.msc`)** → **Forward Lookup Zones** → **`TodTech.local`**.
   - Create a new Host (A) record:
     - **Name:** `rds` (FQDN: `rds.TodTech.local`)
     - **IP Address:** `192.168.10.30`

---

## 2. Deploy Standard Session-Based RDS (`RDS-01`)

1. Provision **`RDS-01`** on VLAN 10 (`192.168.10.30`), join it to `TodTech.local`, and sign in as **`TODTECH\Administrator`**.
2. Initialize the RDS deployment from an elevated **PowerShell** session so all three core roles are registered properly in Server Manager:

```powershell
Start-Service RDMS
Import-Module RemoteDesktop

New-RDSessionDeployment `
  -ConnectionBroker "RDS-01.TodTech.local" `
  -WebAccessServer "RDS-01.TodTech.local" `
  -SessionHost "RDS-01.TodTech.local"
```

3. Verify the active role registration:

```powershell
Get-RDServer
```

4. Reopen **Server Manager** → **Remote Desktop Services** → **Overview** and confirm **Collections** is visible in the left navigation pane.

---

## 3. Enroll & Bind the Internal PKI SAN Certificate (`RDS-01`)

Binding a trusted internal CA certificate eliminates browser SSL warnings on RD Web Access, digitally signs `.rdp` RemoteApp shortcuts, and secures RDP Single Sign-On (SSO).

### 3.1 Enroll the Certificate with SANs
1. Open **`certlm.msc`** → **Personal** → **Certificates** → right-click → **All Tasks** → **Request New Certificate...**
2. Select the **`TodTech-WebServer`** template and click **More information is required to enroll for this certificate**.
3. On the **Subject** tab:
   - **Subject name:** Set Type to **Common name**, add **`rds.TodTech.local`**.
   - **Alternative name:** Set Type to **DNS**, add **both** **`rds.TodTech.local`** and **`RDS-01.TodTech.local`**.
4. Click **OK** → **Enroll** → **Finish**.

### 3.2 Export to PFX & Apply to RDS Roles
1. In **`certlm.msc`**, right-click the newly enrolled **`rds.TodTech.local`** certificate → **All Tasks** → **Export...**
2. Select **Yes, export the private key** (`.PFX`), set a temporary password, and save to **`C:\rds.pfx`**.
3. Open **Server Manager** → **Remote Desktop Services** → **Overview** → **Tasks** → **Edit Deployment Properties** → **Certificates**.
4. For each of the three roles below, click **Select existing certificate...**, browse to **`C:\rds.pfx`**, enter the password, check **Allow the certificate to be added to the Trusted Root Certification Authorities certificate store on the destination computers**, click **OK**, and click **Apply**:
   - **RD Connection Broker - Enable Single Sign On**
   - **RD Connection Broker - Publishing**
   - **RD Web Access**
5. Confirm all three roles display **Level: Trusted** and **Status: OK**, then **delete `C:\rds.pfx`** from disk.

---

## 4. Create the Session Collection & Publish RemoteApps (`RDS-01`)

### 4.1 Create `TodTech-Workspace`
1. In **Server Manager** → **Remote Desktop Services** → **Collections**, click **Tasks** → **Create Session Collection**.
2. **Name:** `TodTech-Workspace`.
3. **RD Session Host servers:** Add **`RDS-01.TodTech.local`**.
4. **User Groups:** Remove **`TODTECH\Domain Users`** and add **`TODTECH\GG_RDS_Users`**.
5. **User Profile Disks:** Leave unchecked for single-host lab testing *(in multi-host production farms, deploy **FSLogix** profile containers backed by a central file share)*.
6. Click **Create** → **Close**.

### 4.2 Install & Publish a Line-of-Business RemoteApp (GnuCash)
> **RDS Rule:** Always install applications on an RD Session Host **for All Users** (into `C:\Program Files` or `C:\Program Files (x86)`), never into a single user's `AppData` directory.

1. Download and install **GnuCash** on **`RDS-01`** as `TODTECH\Administrator` into the default `C:\Program Files (x86)\gnucash` path.
2. In **Server Manager** → **Remote Desktop Services** → **Collections** → **`TodTech-Workspace`**, click **Tasks** → **Publish RemoteApp programs** in the **REMOTEAPP PROGRAMS** tile.
3. Select **GnuCash** (or click **Add...** and browse to `C:\Program Files (x86)\gnucash\bin\gnucash.exe`), then click **Next** → **Publish** → **Close**.

---

## 5. End-to-End Validation (`FIN-PC01`)


### 5.1 Verify SSL Trust & RemoteApp Execution
1. Open Microsoft Edge and navigate to **`https://rds.TodTech.local/RDWeb`**.
   - **Expected:** Valid padlock icon with zero certificate warnings.
2. Sign in as **`TODTECH\Finance.user`**.
   - **Expected:** **GnuCash** (and any published test apps) appear under **TodTech-Workspace**.
3. Click **GnuCash**, open the downloaded `.rdp` file, verify **Publisher: `rds.TodTech.local`** is trusted, and click **Connect**.
   - **Expected:** GnuCash runs seamlessly in its own window on `FIN-PC01` with the RemoteApp taskbar badge, and **Server Manager → Collections → TodTech-Workspace → CONNECTIONS** on `RDS-01` displays an active session for `Finance.user`.

### 5.2 Negative Access Control Test
- Sign out and sign back into `https://rds.TodTech.local/RDWeb` using a domain account **not** in `GG_RDS_Users`.
- **Expected:** The user authenticates to the portal, but `TodTech-Workspace` and all RemoteApps are hidden.

---

## 6. Troubleshooting Log (Real Lab Issues Resolved)

| Symptom / Error | Root Cause | Resolution |
| :--- | :--- | :--- |
| Server Manager displayed *"A Remote Desktop Services deployment does not exist in the server pool"* despite roles being installed. | RDS roles were installed individually without initializing a deployment, or the `RDMS` service was stopped. | Started `RDMS` and ran `New-RDSessionDeployment` in PowerShell to register Broker, Web Access, and Session Host roles. |
| Certificate enrollment failed with CRL error `0x80092013`. | Client/server could not verify the Certificate Revocation List from `PKI-01`. | Published and verified accessible CRL distribution points on `PKI-01`, then re-enrolled. |
| Edge blocked RD Web Access with `NET::ERR_CERT_COMMON_NAME_INVALID`. | Certificate had `CN=rds.TodTech.local` only and was missing the **Subject Alternative Name (SAN)** extension required by modern browsers. | Re-enrolled `TodTech-WebServer` with both `rds.TodTech.local` and `RDS-01.TodTech.local` in **Alternative Name (DNS)**, re-exported `C:\rds.pfx`, re-applied to all three RDS roles, and restarted Edge to clear the SSL cache. |
| `FIN-PC01` could not reach `rds.TodTech.local` during initial testing. | `FIN-PC01` was still configured on isolated external VLAN 30 (`192.168.30.50`, DNS `8.8.8.8`) from Phase 3 VPN testing. | Connected `TodTech-VPN` via `rasdial` to tunnel into VLAN 10 and use `DC-01` DNS (or returned VM to VLAN 20 DHCP). |
