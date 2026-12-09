# MigrationWiz app registrations (API-permission method)

Do this **in both tenants**. Label everything `-Source` / `-Destination`.

1. Sign in to **Microsoft Entra admin center** as Global Administrator (or Application Administrator + Exchange Administrator for consent).
2. **Identity → Applications → App registrations → New registration**
   - Name: `MigrationWiz-Source` (or `-Destination`)
   - Supported account types: **Accounts in this organizational directory only**
   - Redirect URI: leave empty → **Register**
3. **Authentication** → *Advanced settings* → **Allow public client flows = Yes** → Save.
4. **API permissions**
   - Remove **Microsoft Graph → User.Read** (not needed for this project type).
   - **Add a permission → APIs my organization uses → Office 365 Exchange Online**
     - **Delegated permissions → EWS → EWS.AccessAsUser.All**
     - **Application permissions → Other permissions → full_access_as_app**
   - **Grant admin consent for <tenant>** → Yes. The status column must show a **green check: Granted**.
5. **Certificates & secrets → Client secrets → New client secret**
   - Description: `MigrationWiz <project> <date>`; Expires: longer than the project (e.g. 6 months)
   - Copy the **Value** immediately (not the Secret ID). It's shown only once.
6. **Overview:** copy the **Application (client) ID** and **Directory (tenant) ID**.
7. Store the three values in the password vault:
   | Tenant | Client ID | Tenant ID | Secret value | Expires |
   |---|---|---|---|---|
   | Source | | | (vault) | |
   | Destination | | | (vault) | |

### Optional: limit access to specific mailboxes
`full_access_as_app` reaches every mailbox. To scope it, use RBAC for Applications in Exchange Online (management scope + role assignment for the app's service principal) and test with `Test-ServicePrincipalAuthorization`.

### After the project
Delete both app registrations (or at least their secrets). That's part of the close-out checklist in the README.
