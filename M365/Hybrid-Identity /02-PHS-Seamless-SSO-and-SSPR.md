# 02 — Password Hash Sync, Seamless SSO & SSPR with Writeback

[← Back to Repository Index](../../README.md) | [← Previous: UPN, Entra Connect & Hybrid Join](./01-UPN-Entra-Connect-and-Hybrid-Join.md)

This playbook documents how to configure **Seamless Single Sign-On (SSO)** via Group Policy, enable **Self-Service Password Reset (SSPR)** using modern authentication methods, and verify end-to-end **Password Writeback** from Microsoft Entra ID back to on-premises Active Directory (`DC-01`).

---

## Authentication & Writeback Flow

```mermaid
flowchart LR
    User["Domain User<br/>(IT.User on IT-PC01)"] -->|Kerberos Ticket<br/>AZUREADSSOACC| EID["Microsoft Entra ID<br/>(Seamless SSO)"]
    User -->|aka.ms/sspr +<br/>Microsoft Authenticator| EID
    EID -->|Password Writeback<br/>via Entra Connect| AD["On-Premises AD<br/>(DC-01 / TodTech.local)"]
    AD -->|Password Hash Sync<br/>every 2 mins| EID
```

---

## Prerequisites

* **Playbook 01 Completed:** Microsoft Entra Connect Sync installed on `DC-01` with **Password Hash Synchronization (PHS)**, **Seamless SSO**, and **Password writeback** enabled.
* **Licensing:** Test user (`IT.User@digitalstormmarketing.co.uk`) assigned a license that includes **Entra ID P1/P2** (e.g., Microsoft 365 E5 Developer or Business Premium) for on-premises Password Writeback.
* **MFA Registered:** Test user has **Microsoft Authenticator** registered under `https://mysignins.microsoft.com/security-info`.

---

## Step 1: Verify PHS & Seamless SSO in Microsoft Entra ID

1. Sign in to the **Microsoft Entra admin center** (`entra.microsoft.com`).
2. Navigate to **Entra Connect → Connect Sync** and confirm:
   * **Password hash sync:** `Enabled`
   * **Seamless single sign-on:** `Enabled`
3. Navigate to **Users → All users** and confirm synced accounts (e.g., `IT.User@digitalstormmarketing.co.uk`, `Finance.User@digitalstormmarketing.co.uk`) show **On-premises sync enabled = Yes**.

> [!WARNING]
> **Protect the `AZUREADSSOACC` Account:** Seamless SSO creates a computer account named `AZUREADSSOACC` in `TodTech.local` (`Computers` container). Treat this account like a Domain Controller—only Domain Administrators should have permission to manage it, and it should never be deleted or disabled.

---

## Step 2: Deploy Seamless SSO via Group Policy (`DC-01`)

To allow browsers on domain-joined workstations to silently pass Kerberos tickets to Microsoft Entra ID without prompting for a password, add the Seamless SSO endpoint to the **Intranet Zone**.

1. On `DC-01`, press `Win + R`, run `gpmc.msc` (**Group Policy Management**).
2. Expand `TodTech.local` → `_TodTech_Corp`, right-click the **Users** OU, and select **Create a GPO in this domain, and Link it here...**.
3. Name the GPO **`TodTech - Entra Seamless SSO`**, then right-click it and select **Edit**.
4. Navigate to **User Configuration → Policies → Administrative Templates → Windows Components → Internet Explorer → Internet Control Panel → Security Page**.
5. Double-click **Site to Zone Assignment List**, select **Enabled**, click **Show...**, and add:
   * **Value name:** `https://autologon.microsoftazuread-sso.com`
   * **Value:** `1` *(Zone 1 = Intranet Zone)*
6. Click **OK** twice to save.
7. Expand **Security Page → Intranet Zone**, double-click **Allow updates to status bar via script**, select **Enabled**, set the Options dropdown to **Enable**, and click **OK**.

### Verify Seamless SSO on a Workstation
1. Sign in to `IT-PC01` or `FIN-PC01` as a synced user, open Command Prompt, and run:
   ```cmd
   gpupdate /force
   ```
2. Open **Microsoft Edge** and navigate to `https://myapps.microsoft.com/digitalstormmarketing.co.uk`.
3. **Expected Result:** Edge signs in automatically without prompting for a password (only prompting for MFA registration if the user has not registered yet).

---

## Step 3: Configure Modern SSPR & Password Writeback

Microsoft has unified MFA and SSPR methods under the modern **Authentication methods policy**.

> [!IMPORTANT]
> **Security Questions Are Retiring (March 2027):** Do not enable legacy Security Questions in the SSPR blade. Always use modern methods—such as **Microsoft Authenticator** or **Email OTP**—managed through the unified **Authentication methods policy**.

1. In the **Microsoft Entra admin center**, go to **Entra ID → Password reset → Properties**.
2. Set **Self service password reset enabled** to **All** (or **Selected** for a pilot group) and click **Save**.
3. Select **Authentication methods** (under Password reset):
   * Set **Number of methods required to reset** to **1** *(lab)* or **2** *(production best practice)*.
   * Uncheck **Security questions** and click **Save**.
4. Go to **Protection → Authentication methods → Policies** (or click the **auth methods policy** link at the bottom of the SSPR page):
   * Click **Microsoft Authenticator**, ensure **Enable** is toggled **On** and **Target** is set to **All users**, then click **Save**.
5. Return to **Password reset → On-premises integration**:
   * Check **Enable password write back for synced users**.
   * *(Optional)* Set **Allow users to unlock accounts without resetting their password** to **Yes**.
   * Click **Save**.

---

## Step 4: End-to-End Verification (Cloud-to-On-Prem Reset)

1. Open an **InPrivate / Incognito** browser window and go to `https://aka.ms/sspr` (or change the password via `https://mysignins.microsoft.com/security-info`).
2. Enter `IT.User@digitalstormmarketing.co.uk`, complete the CAPTCHA, and approve the **Microsoft Authenticator** push notification.
3. Set a new password that satisfies the `TodTech.local` Active Directory complexity policy.
4. Confirm the portal displays **"Success, password changed"** / **"Your password has been reset"**.
5. Lock or sign out of **`IT-PC01`** and sign back in to Windows using the **new password**.

<details>
<summary>Verification Checklist (Expected Results)</summary>

* [x] Seamless SSO skips the password prompt on `https://myapps.microsoft.com/digitalstormmarketing.co.uk`
* [x] Security Questions disabled; Microsoft Authenticator enabled in unified Authentication methods policy
* [x] Cloud password reset succeeds with Password Writeback enabled
* [x] Domain workstation (`IT-PC01`) immediately accepts the new password at the Windows lock screen

</details>
