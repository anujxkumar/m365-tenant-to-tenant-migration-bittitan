# Microsoft 365 tenant-to-tenant migration with BitTitan MigrationWiz

> **Use this when:** moving a small or mid-size organization (mail, OneDrive, SharePoint/Teams) from one M365 tenant to another, keeping the same email domain.
> **Platforms:** Microsoft 365, Entra ID, BitTitan MigrationWiz  ·  **Effort:** ~1–2 h per user + fixed overhead  ·  **Risk:** Medium–High (domain cutover)
>
> **Try it:** [Interactive simulation: Tenant-to-tenant mailbox migration](https://anujxkumar.github.io/sim.html), practise the console steps in a safe, modelled environment.

> [!NOTE]
> **In plain words:** This moves a whole company's email, OneDrive files and SharePoint or Teams sites from one Microsoft 365 setup to another, while everyone keeps the same email address. Most data is copied in the background beforehand, so the actual switch happens over a weekend.
>
> **Who it helps:** Companies that have been bought, sold, split or merged.  
> **What you end up with:** Everyone signing in to the new tenant with the same address, data and permissions copied, and the old tenant ready to retire.  
> **Real-world size:** About 1–2 hours per user, plus fixed setup time.

**At a glance**

```mermaid
flowchart LR
  S["Source tenant"] -- "MigrationWiz<br/>pre-stage" --> T["Target tenant"]
  T --> D["Delta sync"]
  D --> C["Cutover:<br/>move domain, MX"]
  C --> F["Final delta"]
  F --> U["Users on<br/>new tenant"]
```

## See it in action

[![Microsoft 365 tenant-to-tenant mailbox migration simulation](https://anujxkumar.github.io/assets/shot-t2t-admin-center.jpg)](https://anujxkumar.github.io/sim.html)

*Microsoft 365 tenant-to-tenant mailbox migration simulation. The simulation uses a fictional company (Contoso) and runs in your browser. [Try it yourself](https://anujxkumar.github.io/sim.html) (free, no sign-up).*

## Contents
- [Repository contents](#repository-contents)
- [1. Overview & scope](#1-overview--scope)
- [2. Review / discovery](#2-review--discovery)
- [3. Planning](#3-planning)
- [4. Deployment / configuration](#4-deployment--configuration)
- [5. Validation & testing](#5-validation--testing)
- [6. Rollback](#6-rollback)
- [7. Findings & exceptions](#7-findings--exceptions)
- [8. Lessons learned](#8-lessons-learned)
- [9. Close-out](#9-close-out)
- [References](#references)

## Repository contents
| Path | What it is | Used in |
|---|---|---|
| [`docs/app-registration-step-by-step.md`](docs/app-registration-step-by-step.md) | Source and destination app registrations for MigrationWiz (API-permission method), click by click | [3. Planning](#3-planning) |
| [`docs/licensing-and-scope.md`](docs/licensing-and-scope.md) | Choosing BitTitan licences per workload; what to move by tool, by hand, or exclude | [3. Planning](#3-planning) |
| [`docs/migrationwiz-projects.md`](docs/migrationwiz-projects.md) | Mailbox, archive and document projects: endpoints, advanced options, pre-stage and delta passes | [4. Phase 2](#phase-2--migrationwiz-projects) |
| [`docs/user-communications.md`](docs/user-communications.md) | T-7, T-1 and Monday-morning emails plus a one-page "what to do after the move" guide | [4. Phase 4](#phase-4--post-cutover) |
| [`scripts/Get-OneDriveUsageSummary.ps1`](scripts/Get-OneDriveUsageSummary.ps1) | Sizing table from the OneDrive usage export (binary GB, stale-account flags) | [2. Review](#2-review--discovery) |
| [`scripts/Find-DomainReferences.ps1`](scripts/Find-DomainReferences.ps1) | Everything in the source tenant still using the domain (cutover blocker check) | [2. Review](#2-review--discovery), [Phase 3](#phase-3--cutover) |
| [`scripts/New-DestinationUsers.ps1`](scripts/New-DestinationUsers.ps1) | Create and license destination users from a CSV (Microsoft Graph) | [Phase 1](#phase-1--destination-prep) |
| [`scripts/Switch-SourceToOnMicrosoft.ps1`](scripts/Switch-SourceToOnMicrosoft.ps1) | Cutover: move UPNs/SMTP in the source to `@source.onmicrosoft.com` and write the old→new map for MigrationWiz | [Phase 3](#phase-3--cutover) |
| [`templates/cutover-plan.md`](templates/cutover-plan.md) | Cutover runbook template | [Phase 4](#phase-4--post-cutover) |

---

## 1. Overview & scope
| In scope | Out of scope (unless agreed) |
|---|---|
| Mailboxes (+ archives), OneDrive, SharePoint sites, Teams-connected sites, optionally Teams channels/chats | Public folders, Power Platform, third-party SaaS SSO, device re-enrollment |

**End state:** users sign in to the destination tenant with the same email address; mail flows to the destination; data and permissions are copied; the source is ready to retire.

---

## 2. Review / discovery

### Inventory (source tenant)
| Data | How |
|---|---|
| Users, licenses, mailbox sizes | `Get-EXOMailbox -ResultSize Unlimited \| Get-EXOMailboxStatistics` |
| OneDrive usage | Admin center → Reports → Usage → OneDrive → **Export CSV** → [`Get-OneDriveUsageSummary.ps1`](scripts/Get-OneDriveUsageSummary.ps1) |
| SharePoint sites + size | SharePoint admin → Active sites → export; note which are **Teams-connected** |
| Teams: channels, private/shared channels, chat history needed? | Teams admin center; ask the client |
| Shared mailboxes, DLs, M365 groups, contacts | `Get-EXORecipient` by type |
| Everything using the domain | [`Find-DomainReferences.ps1`](scripts/Find-DomainReferences.ps1) |

Commands (source tenant):
```powershell
Connect-ExchangeOnline -UserPrincipalName admin@source.onmicrosoft.com

# Mailbox sizes and item counts
Get-EXOMailbox -ResultSize Unlimited | Get-EXOMailboxStatistics |
  Select-Object DisplayName, ItemCount, TotalItemSize |
  Export-Csv .\mailbox-sizes.csv -NoTypeInformation

# OneDrive sizing from the admin-center usage export (binary GB, stale-account flags)
.\scripts\Get-OneDriveUsageSummary.ps1 -Path .\OneDriveUsageAccountDetail.csv -StaleDays 90 -OutCsv .\onedrive-sizing.csv

# Everything still using the domain (re-run at T-2 and before cutover)
Connect-MgGraph -Scopes 'User.Read.All','Group.Read.All'
.\scripts\Find-DomainReferences.ps1 -Domain contoso.com | Export-Csv .\domain-refs.csv -NoTypeInformation
```

### Questions for the client
1. Is **Teams chat history** required, or only files? (This changes the license type, see Planning.)
2. Any stale accounts to exclude? (Check `Last Activity Date` and `Is Deleted` in the usage export.)
3. Who owns public DNS, and who will be available during the cutover window?
4. Other services using the domain: Intune, SSO apps, scanners/SMTP relay?

---

## 3. Planning

### Licensing (MigrationWiz)
| Need | License type | Notes |
|---|---|---|
| Mail only | User Migration Bundle / Mailbox | Per user |
| OneDrive + mail per user | User Migration Bundle | Covers mailbox + OneDrive |
| SharePoint document libraries only | **Shared Document** licenses (sized in GB tiers) | Buy by total site size |
| Teams incl. channel conversations + chats | **Tenant Migration Bundle** | Higher cost; preserves conversations |

Worked example (sanitized): 11 users + 5 Teams-connected sites (~200 GB). The files-only option cost roughly 2/3 of the Tenant Migration Bundle option. Recommend the bundle **only if chat history matters to the business**.

Full licence and scope decision guide: [`docs/licensing-and-scope.md`](docs/licensing-and-scope.md).

### Authentication: API-permission method (both tenants)
One app registration **per tenant**:
1. Entra → App registrations → New (single-tenant), named `MigrationWiz-Source` / `MigrationWiz-Destination`.
2. Authentication → **Allow public client flows = Yes**.
3. API permissions → *Office 365 Exchange Online*:
   - Delegated → `EWS.AccessAsUser.All`
   - Application → `full_access_as_app`
   - **Grant admin consent** (the status must show green "Granted").
4. Certificates & secrets → new secret. Copy the **Value** (not the Secret ID) and set an expiry longer than the project.
5. Record the Client ID, Tenant ID and Secret Value for each tenant, and store them in the vault.

Click-by-click version: [`docs/app-registration-step-by-step.md`](docs/app-registration-step-by-step.md).

> **Check BitTitan's current article before you create the apps.** Microsoft retired the Exchange ApplicationImpersonation role, and BitTitan changed the required permissions again in 2026 (MFA/PKCE support, `Exchange.ManageAsApp`, optional scoping instead of `full_access_as_app`). The permissions above are what this project used; the BitTitan links in [References](#references) are the source of truth.

### Timeline
| T-minus | Activity |
|---|---|
| T-14 | Inventory, licensing, app registrations, destination users created (`@dest.onmicrosoft.com`) and licensed |
| T-10 | MigrationWiz projects, verify credentials, **pilot 2–3 users** |
| T-7 → T-1 | **Pre-stage** passes (mail older than N days, OneDrive, SharePoint) |
| T-2 | Lower DNS TTLs (MX, autodiscover) to 300 s; run `Find-DomainReferences.ps1` and clean up |
| T-0 (weekend) | Cutover (see Deployment Phase 3) |
| T+1 → T+5 | Hypercare: Outlook profiles, mobile, OneDrive sync, issues |
| T+30 | Source licenses removed, tenant retired |

### Risk register
| Risk | Mitigation |
|---|---|
| Mail bounces between domain removal and verification | Clean all references in advance; destination ready to verify immediately; short window |
| Client secret expires mid-project | Expiry > project length; calendar reminder |
| Admin consent not effective yet | Wait several minutes and retry the credential verification |
| Users lose Outlook data | Hypercare guide: new profile, OST rebuild |

---

## 4. Deployment / configuration

### Phase 1 — Destination prep
1. Create users (`@dest.onmicrosoft.com`), assign licenses, and create shared mailboxes, groups and Teams.
   ```powershell
   Connect-MgGraph -Scopes 'User.ReadWrite.All','Organization.Read.All'
   # dry run first, then drop -WhatIf; initial passwords go to .\initial-passwords.csv
   .\scripts\New-DestinationUsers.ps1 -Csv .\users.csv -TenantDomain dest.onmicrosoft.com -WhatIf
   ```
2. Pre-create SharePoint/Teams sites with matching structure.

### Phase 2 — MigrationWiz projects
Endpoints, advanced options and pass settings for each project: [`docs/migrationwiz-projects.md`](docs/migrationwiz-projects.md).

1. **Mailbox project**: source endpoint = source Client ID / Tenant ID / Secret; destination endpoint = destination values. Advanced options: set the ones BitTitan's API-permissions article lists for Microsoft 365 endpoints (the app registration replaces the retired impersonation role).
2. **Archive project** if archives exist.
3. **Document/Collaboration project** for OneDrive/SharePoint/Teams, per licensing choice.
4. Add items via CSV with source → destination address mapping.
5. **Verify credentials** on 2 users → **pilot** → **pre-stage** the rest.

### Phase 3 — Cutover
1. Final check: `Find-DomainReferences.ps1` returns **zero** objects in the source.
2. Source: switch all UPNs, primary SMTP, aliases, groups and contacts to `@source.onmicrosoft.com`, then **remove the domain**.
   ```powershell
   Connect-ExchangeOnline; Connect-MgGraph -Scopes 'User.ReadWrite.All'
   .\scripts\Switch-SourceToOnMicrosoft.ps1 -Domain contoso.com -OnMicrosoft source.onmicrosoft.com -WhatIf
   # review, run without -WhatIf; it writes .\address-map.csv (old -> new) for step 3
   .\scripts\Find-DomainReferences.ps1 -Domain contoso.com   # must return nothing
   ```
   Then Microsoft 365 admin center → Settings → Domains → the domain → **Remove**.
3. **MigrationWiz:** update the source addresses to `@source.onmicrosoft.com` using `address-map.csv` (bulk edit / re-import) ← easy to miss.
4. Destination: add the domain, publish the `MS=msXXXXXXXX` TXT value at the public DNS host, then **Verify**.
5. Destination: set the domain as primary UPN/SMTP for users and groups.
6. DNS: MX, Autodiscover CNAME, SPF, **new DKIM CNAMEs** (tenant-specific), then enable DKIM in Defender. Confirm DMARC.
7. Run the **full / delta** pass.

### Phase 4 — Post-cutover
Outlook profiles, mobile mail, OneDrive sync client re-sign-in, Teams sign-in; restore TTLs.

- User emails (T-7, T-1, Monday morning) and the one-page after-move guide: [`docs/user-communications.md`](docs/user-communications.md)
- Hour-by-hour cutover runbook to copy per project: [`templates/cutover-plan.md`](templates/cutover-plan.md)

---

## 5. Validation & testing
| Test | Expected |
|---|---|
| External mail → user | Delivered to the **destination** mailbox (check message trace) |
| User → external | SPF/DKIM/DMARC pass (check headers) |
| Item counts | MigrationWiz statistics vs source within tolerance |
| OneDrive / SharePoint | Spot-check files and permissions for 3 users/sites |
| Teams | Channels present; chats if bundle licensed |
| Autodiscover | Outlook new profile connects with email + password only |

---

## 6. Rollback
- **Before domain removal:** nothing has changed for users, so simply stop.
- **After domain removal, before verification:** re-add and re-verify the domain in the source (the TXT value is still in DNS if you kept it), and revert MX.
- **After MX moves:** the point of no return in practice. Fix forward.

---

## 7. Findings & exceptions
| # | Finding | Impact | Action |
|---|---|---|---|
| F1 | Nearly all "SharePoint" data was behind **Teams-connected sites**, not standalone sites | Sizing/licensing must treat them as Teams | Sized per site; offered files-only vs bundle |
| F2 | Data concentrated in a handful of heavy OneDrive users | They drive pre-stage duration | Pre-stage those users first |
| F3 | Accounts with 0 GB and no activity date / months-old last activity | Paying to migrate unused accounts | Flag to the client for exclusion |
| F4 | `Storage Used (Byte)` ÷ 10⁹ didn't match the admin center | Over/under-sized estimates | Use ÷ 1024³ (binary GB) to match the portal |
| F5 | Client asked to "add the TXT now" | A domain can be verified in only one tenant at a time | TXT can be pre-published; verification works only after removal from the source |

---

## 8. Lessons learned
1. Ask about **Teams chat history** before quoting. It changes the license and the price.
2. Clean domain references **days** before cutover; removal fails on a single forgotten contact.
3. Update MigrationWiz source addresses after the domain moves.
4. DKIM is tenant-specific. Plan new CNAMEs, don't copy the old ones.

## 9. Close-out
- [ ] Migration statistics report exported from MigrationWiz
- [ ] DNS records documented (before/after)
- [ ] App registrations and client secrets **deleted** in both tenants
- [ ] Source licences removed; tenant retirement date agreed

---

## Symptoms and error messages this guide helps with

If you searched for one of these, you're in the right place:

- **Microsoft 365 tenant-to-tenant mailbox migration with BitTitan MigrationWiz**: Full project runbook.
- **Can't add the domain to the new tenant because it's still used in the old tenant**: Domain must be removed from the source tenant first (cutover order).
- **MigrationWiz credential or permission errors on source or destination**: App permissions and admin consent.
- **Users' email addresses must keep working after a tenant migration**: Domain move and MX cutover timing.

## References
**BitTitan Help Center**
- [Exchange Online (Microsoft 365) to Exchange Online (Microsoft 365) migration guide](https://help.bittitan.com/hc/en-us/articles/6488570876955)
- [M365 mailbox and archive migrations: performing migration using only API permissions](https://help.bittitan.com/hc/en-us/articles/27481872521115)
- [M365 mailbox and archive migrations: scoping option for API permissions](https://help.bittitan.com/hc/en-us/articles/27712633347099)
- [Requirements and changes for Microsoft 365 migrations under the new MFA enforcement](https://help.bittitan.com/hc/en-us/articles/41176471607579)
- [Authentication methods for Microsoft 365 migrations](https://help.bittitan.com/hc/en-us/articles/360034124813)
- [Microsoft 365 mailbox migration FAQ](https://help.bittitan.com/hc/en-us/articles/360044916654)

**Microsoft Learn**
- [Add a domain to Microsoft 365](https://learn.microsoft.com/microsoft-365/admin/setup/add-domain)
- [Remove a domain](https://learn.microsoft.com/microsoft-365/admin/get-help-with-domains/remove-a-domain)
- [Add DNS records at any DNS hosting provider](https://learn.microsoft.com/microsoft-365/admin/get-help-with-domains/create-dns-records-at-any-dns-hosting-provider)
- [Set up SPF](https://learn.microsoft.com/defender-office-365/email-authentication-spf-configure) · [DKIM](https://learn.microsoft.com/defender-office-365/email-authentication-dkim-configure) · [DMARC](https://learn.microsoft.com/defender-office-365/email-authentication-dmarc-configure)
- [Connect to Exchange Online PowerShell](https://learn.microsoft.com/powershell/exchange/connect-to-exchange-online-powershell)
- [Get-EXOMailboxStatistics](https://learn.microsoft.com/powershell/module/exchangepowershell/get-exomailboxstatistics)
- [OneDrive usage report](https://learn.microsoft.com/microsoft-365/admin/activity-reports/onedrive-for-business-usage-ww)
- [Message trace in the Exchange admin center](https://learn.microsoft.com/exchange/monitoring/trace-an-email-message/message-trace-modern-eac)
- [Register an application in Microsoft Entra ID](https://learn.microsoft.com/entra/identity-platform/quickstart-register-app)
- [Connect-MgGraph](https://learn.microsoft.com/powershell/module/microsoft.graph.authentication/connect-mggraph) · [Create user (Graph API)](https://learn.microsoft.com/graph/api/user-post-users)
- [Cross-tenant mailbox migration (Microsoft's native alternative)](https://learn.microsoft.com/microsoft-365/migration/cross-tenant-mailbox-migration)
