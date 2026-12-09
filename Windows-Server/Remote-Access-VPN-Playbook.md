# Enterprise Remote Access & SSTP VPN Playbook (RRAS + NPS + Internal PKI)

**Environment:** `TodTech.local` (Hyper-V Lab)  
**Target Server:** `VPN-01` (Windows Server 2022 Standard, Gen 2 VM)  
**Protocol:** SSTP (TCP 443) with Internal PKI Certificate & Active Directory NPS Authorization  

---

## 1. Architecture & Network Design

`VPN-01` is deployed as a dual-homed edge server bridging the simulated external network (**VLAN 30**) and the internal server network (**VLAN 10**).

| Component / Parameter | Configuration | Notes |
| :--- | :--- | :--- |
| **VM Storage** | `D:\Hyper-V\VPN-01` | Dedicated secondary drive |
| **NIC 1 (`Internal_LAN`)** | VLAN 10 — `192.168.10.25/24` | No Default Gateway; DNS: `DC-01` (`192.168.10.10`), `SRV-02` |
| **NIC 2 (`External_WAN`)** | VLAN 30 — `192.168.30.25/24` | Gateway: `192.168.30.1`; DNS blank & unchecked from registration |
| **VPN Static IP Pool** | `192.168.10.200 – 192.168.10.220` | 21 IPs; outside VLAN 10 DHCP scope (`192.168.10.50–150`) |
| **VPN Endpoint FQDN** | `vpn.TodTech.local` | DNS A-record pointing to `192.168.30.25` |
| **Access Control Group** | `TODTECH\GG_VPN_Users` | Global Security Group enforced via NPS |

---

## 2. Active Directory & DNS Prerequisites (`DC-01`)

1. **Create Security Group:** In Active Directory Users and Computers (`dsa.msc`), create a Global Security Group named **`GG_VPN_Users`** and add authorized test accounts (e.g., `Finance.user`).
2. **Create DNS Record:** In DNS Manager (`dnsmgmt.msc`), add an **A-record** under `TodTech.local`:
   * **Name:** `vpn` (`vpn.TodTech.local`)
   * **IP Address:** `192.168.30.25`

---

## 3. Server Build & Domain Join (`VPN-01`)

1. Configure `Internal_LAN` and `External_WAN` per the table above.
2. **Temporarily disable `External_WAN`** in `ncpa.cpl` before joining the domain.
   * *Why:* Prevents `A general network error occurred` caused by Windows routing NetBIOS/SMB name-validation traffic out the external default gateway.
3. Rename the server to **`VPN-01`**, join **`TodTech.local`**, and reboot.
4. Re-enable **`External_WAN`** in `ncpa.cpl` and verify connectivity to both `192.168.10.10` and `192.168.30.1`.

---
## 4. PKI Certificate Template & Enrollment (`PKI-01` & `VPN-01`)

SSTP operates over HTTPS (TLS/443) and requires a **Server Authentication** certificate with a private key in the Local Computer store.

### 4.1 Create & Publish the Certificate Template (`PKI-01`)
1. On **`PKI-01`**, press `Win + R`, type **`certsrv.msc`**, and press Enter.
2. Expand your CA (`TodTech-PKI-01-CA`), right-click **Certificate Templates**, and select **Manage** (opens the Certificate Templates Console).
3. Find the built-in **Web Server** template, right-click it, and select **Duplicate Template**.
4. Configure the duplicated template:
   * **General tab:** Set **Template display name** to **`TodTech-VPN-Server`** and **Validity period** to **`2 years`**.
   * **Subject Name tab:** Confirm **Supply in the request** is selected (required to specify custom DNS/SAN names).
   * **Security tab:** Click **Add...** → **Object Types...** → check **Computers** → click **OK**. Type **`VPN-01`**, click **Check Names** → **OK**, and grant **`VPN-01`** **Read** and **Enroll** permissions.
5. Click **OK** to save the template and close the Certificate Templates Console.
6. Back in **Certification Authority** (`certsrv.msc`), right-click **Certificate Templates** → **New** → **Certificate Template to Issue**.
7. Select **`TodTech-VPN-Server`** and click **OK**.
8. **Verify:** `TodTech-VPN-Server` now appears in the **Certificate Templates** list on `PKI-01`.

### 4.2 Enroll the VPN Certificate (`VPN-01`)
1. On **`VPN-01`**, press `Win + R`, type **`certlm.msc`**, and press Enter.
2. Expand **Personal** → right-click **Certificates** → **All Tasks** → **Request New Certificate...**
3. Click **Next** on *Before You Begin*, then click **Next** on *Select Certificate Enrollment Policy* (**Active Directory Enrollment Policy**).
4. Check the box next to **`TodTech-VPN-Server`**, then click the blue link below it: **"More information is required to enroll for this certificate. Click here to configure settings."**
5. In the **Certificate Properties** window, go to the **Subject** tab:
   * **Subject name:** Set **Type** to **Common name**, enter **`vpn.TodTech.local`** in **Value**, and click **Add >**.
   * **Alternative name:** Set **Type** to **DNS**, enter **`vpn.TodTech.local`** in **Value**, and click **Add >**. Repeat to add **`VPN-01.TodTech.local`**.
6. Click **OK** to close Certificate Properties, then click **Enroll** → **Finish**.
7. **Verify:** `vpn.TodTech.local` appears under **Personal → Certificates** with **Intended Purposes** showing **Server Authentication** and a small key icon indicating the private key is present.

---

## 5. Role Installation & RRAS Configuration (`VPN-01`)

### 5.1 Install Roles
In **Server Manager → Manage → Add Roles and Features**, install:
* **Network Policy and Access Services (NPS)**
* **Remote Access** → Role Service: **DirectAccess and VPN (RAS)** (auto-selects **Routing**)

### 5.2 Enable RRAS
1. Open **`rrasmgmt.msc`**, right-click **`VPN-01 (local)`** → **Configure and Enable Routing and Remote Access**.
2. Select **Remote access (dial-up or VPN)** → **VPN**.
3. Select **`External_WAN`** (`192.168.30.25`) as the public interface.
4. Select **From a specified range of addresses** → add **`192.168.10.200` – `192.168.10.220`**.
5. Select **No, use Routing and Remote Access to authenticate connection requests** (delegates locally to NPS) and click **Finish**.

### 5.3 Bind Certificate & Set Internal DNS Adapter
Right-click **`VPN-01 (local)`** → **Properties**:
* **Security Tab:**
  * Under **SSL Certificate Binding**, select **`vpn.TodTech.local`**.
  * Under **Authentication Methods**, enable **EAP** and **MS-CHAP v2**.
* **IPv4 Tab:**
  * Under **Use the following adapter to obtain DHCP, DNS, and WINS addresses for dial-up clients**, change the dropdown from `External_WAN` to **`Internal_LAN`**.
* Click **Apply → OK**, then right-click **`VPN-01 (local)`** → **All Tasks → Restart**.

---

## 6. NPS Authorization Policy (`VPN-01`)

1. Open **`nps.msc`**, right-click **NPS (Local)** → **Register server in Active Directory**.
2. Expand **Policies** → right-click **Network Policies** → **New**:
   * **Policy Name:** `Allow_TodTech_VPN_Users`
   * **Type of network access server:** `Remote Access Server (VPN-Dial up)`
   * **Conditions:** Add **Windows Groups** → click **Locations...**, select **`TodTech.local`**, and add **`TODTECH\GG_VPN_Users`**.
   * **Access Permission:** `Access granted`
   * **Authentication Methods:** Add **`Microsoft: Secured password (EAP-MSCHAP v2)`** and keep **`MS-CHAP-v2`** checked. Uncheck legacy **MS-CHAP (v1)**, CHAP, and PAP.
3. Move **`Allow_TodTech_VPN_Users`** to **Processing Order `1`** (above the default deny policies).

---

## 7. Client Configuration & Validation (`FIN-PC01`)

### 7.1 Simulate External Client (VLAN 30)
Move a domain-joined Windows 11 VM (`FIN-PC01`) to **VLAN 30** in Hyper-V Manager and assign:
* **IP:** `192.168.30.50/24` | **Gateway:** `192.168.30.1` | **DNS:** `8.8.8.8`

*(If Control Panel is blocked by GPO, configure via elevated Command Prompt: `netsh interface ip set address name="Ethernet" static 192.168.30.50 255.255.255.0 192.168.30.1` and `netsh interface ip set dns name="Ethernet" static 8.8.8.8`.)*

### 7.2 Create the SSTP VPN Profile (Choose Manual or PowerShell)

> **Lab Note (CRL Check):** Because isolated VLAN 30 clients cannot reach the internal `PKI-01` CRL endpoint, disable client-side SSTP CRL checking for lab testing. In production, publish the CA CRL to a public HTTP endpoint.

#### Option A: Manual GUI Method (Windows 11 Settings)
1. **Map VPN FQDN:** Open **Notepad as Administrator**, open `C:\Windows\System32\drivers\etc\hosts`, add `192.168.30.25   vpn.TodTech.local` at the bottom, and save.
2. **Lab CRL Bypass:** Open **PowerShell as Administrator** and run:
   ```powershell
   New-ItemProperty -Path "HKLM:\SYSTEM\CurrentControlSet\Services\SstpSvc\Parameters" -Name "NoCertRevocationCheck" -Value 1 -PropertyType DWORD -Force
   Restart-Service SstpSvc -Force
   ```
3. **Create VPN Profile:** Go to **Settings → Network & internet → VPN → Add VPN** and enter:
   * **VPN provider:** `Windows (built-in)`
   * **Connection name:** `TodTech-VPN`
   * **Server name or address:** `vpn.TodTech.local`
   * **VPN type:** `Secure Socket Tunneling Protocol (SSTP)`
   * **Type of sign-in info:** `User name and password`
4. Click **Save**.

#### Option B: Automated PowerShell Direct Method (from Hyper-V Host)
Use this to provision `FIN-PC01` remotely over VMBus (ideal when Settings/Control Panel is restricted by GPO):

```powershell
Invoke-Command -VMName "FIN-PC01" -Credential (Get-Credential) -ScriptBlock {
    # Map VPN FQDN in hosts file
    $hosts = "$env:SystemRoot\System32\drivers\etc\hosts"
    attrib -r $hosts
    Add-Content -Path $hosts -Value "`r`n192.168.30.25`tvpn.TodTech.local"

    # Lab-only: Bypass SSTP CRL check from isolated VLAN 30
    New-ItemProperty -Path "HKLM:\SYSTEM\CurrentControlSet\Services\SstpSvc\Parameters" -Name "NoCertRevocationCheck" -Value 1 -PropertyType DWORD -Force
    Restart-Service SstpSvc -Force

    # Create All-User SSTP VPN profile
    Add-VpnConnection -Name "TodTech-VPN" `
        -ServerAddress "vpn.TodTech.local" `
        -TunnelType "Sstp" `
        -EncryptionLevel "Required" `
        -AuthenticationMethod "MSChapv2" `
        -AllUserConnection -Force
}
```

### 7.3 Connection, Tunneling & Negative Tests (`FIN-PC01`)
Run all validation checks on **`FIN-PC01`** using PowerShell (or Command Prompt for `rasdial`/`ipconfig`/`ping`):

```powershell
# 1. Connect with an authorized GG_VPN_Users account
rasdial "TodTech-VPN" "TODTECH\Finance.user" *

# 2. Verify IP pool assignment (192.168.10.200-220) and Full Tunneling (Default Gateway 0.0.0.0)
ipconfig
route print 0.0.0.0

# 3. Verify internal LAN routing and AD DNS resolution across the tunnel
ping 192.168.10.10
nslookup dc-01.TodTech.local

# 4. Switch to Split Tunneling (run in elevated PowerShell) and reconnect
rasdial "TodTech-VPN" /disconnect
Set-VpnConnection -Name "TodTech-VPN" -AllUserConnection -SplitTunneling $true
rasdial "TodTech-VPN" "TODTECH\Finance.user" *

# 5. Verify Split Tunneling (Default Gateway 0.0.0.0 is removed; internal LAN still pings)
ipconfig
ping 192.168.10.10

# 6. Negative Test: Disconnect and test with a non-GG_VPN_Users account
# Expected: Rejected (Error 812) and Event ID 6273 logged in Security Event Log on VPN-01
rasdial "TodTech-VPN" /disconnect
rasdial "TodTech-VPN" "TODTECH\<unauthorized_user>" *
```

---

## 8. Troubleshooting Reference

| Issue / Error | Root Cause | Resolution |
| :--- | :--- | :--- |
| `A general network error occurred` on domain join | Dual-homed server routing join traffic via `External_WAN` | Temporarily disable `External_WAN` during domain join, then re-enable. |
| `0x80092013 CRYPT_E_REVOCATION_OFFLINE` on cert enrollment | Expired CRL or stopped IIS on `PKI-01` | Open `certsrv.msc` on `PKI-01` → **Revoked Certificates → Publish → New CRL**, restart `CertSvc`, and verify IIS Default Web Site is started. |
| `GG_VPN_Users` not found in NPS | Object picker defaulting to local `VPN-01` | Click **Locations...** and change to **`TodTech.local`**. |
| VPN connects but cannot resolve internal names | RRAS IPv4 adapter set to `External_WAN` | In `rrasmgmt.msc` → **Properties → IPv4**, set adapter to **`Internal_LAN`** and restart RRAS. |
| Client SSTP fails with revocation server offline | External VLAN 30 client cannot reach internal `PKI-01` CRL | Publish CRL externally (production) or set `NoCertRevocationCheck = 1` under `SstpSvc\Parameters` (lab). |
