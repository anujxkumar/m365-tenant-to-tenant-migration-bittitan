# Microsoft 365 tenant-to-tenant migration with BitTitan MigrationWiz

> **Use this when:** moving a small or mid-size organization (mail, OneDrive, SharePoint/Teams) from one M365 tenant to another, keeping the same email domain.
> **Platforms:** Microsoft 365, Entra ID, BitTitan MigrationWiz  ·  **Effort:** ~1–2 h per user + fixed overhead  ·  **Risk:** Medium–High (domain cutover)

Scripts:
- [`scripts/Get-OneDriveUsageSummary.ps1`](scripts/Get-OneDriveUsageSummary.ps1): turns the OneDrive usage CSV into a sizing table
- [`scripts/Find-DomainReferences.ps1`](scripts/Find-DomainReferences.ps1): lists every object still using the domain in the source tenant (cutover blocker check)

## Repository contents
| Path | What it is |
|---|---|
| [`docs/app-registration-step-by-step.md`](docs/app-registration-step-by-step.md) | Source and destination app registrations for MigrationWiz (API-permission method), click by click |
| [`docs/licensing-and-scope.md`](docs/licensing-and-scope.md) | Choosing BitTitan licences per workload; what to move by tool, by hand, or exclude |
| [`docs/migrationwiz-projects.md`](docs/migrationwiz-projects.md) | Mailbox, archive and document projects: endpoints, advanced options, pre-stage and delta passes |
| [`docs/user-communications.md`](docs/user-communications.md) | T-7, T-1 and Monday-morning emails plus a one-page "what to do after the move" guide |
| [`scripts/Get-OneDriveUsageSummary.ps1`](scripts/Get-OneDriveUsageSummary.ps1) | Sizing table from the OneDrive usage export (binary GB, stale-account flags) |
| [`scripts/Find-DomainReferences.ps1`](scripts/Find-DomainReferences.ps1) | Everything in the source tenant still using the domain (cutover blocker check) |
| [`scripts/New-DestinationUsers.ps1`](scripts/New-DestinationUsers.ps1) | Create and license destination users from a CSV (Microsoft Graph) |
| [`scripts/Switch-SourceToOnMicrosoft.ps1`](scripts/Switch-SourceToOnMicrosoft.ps1) | Cutover: move UPNs/SMTP in the source to `@source.onmicrosoft.com` and write the old→new map for MigrationWiz |
| [`templates/cutover-plan.md`](templates/cutover-plan.md) | Cutover runbook template |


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
2. Pre-create SharePoint/Teams sites with matching structure.

### Phase 2 — MigrationWiz projects
1. **Mailbox project**: source endpoint = source Client ID / Tenant ID / Secret; destination endpoint = destination values. Advanced options: **Use Impersonation to Authenticate** on both sides.
2. **Archive project** if archives exist.
3. **Document/Collaboration project** for OneDrive/SharePoint/Teams, per licensing choice.
4. Add items via CSV with source → destination address mapping.
5. **Verify credentials** on 2 users → **pilot** → **pre-stage** the rest.

### Phase 3 — Cutover
1. Final check: `Find-DomainReferences.ps1` returns **zero** objects in the source.
2. Source: switch all UPNs, primary SMTP, aliases, groups and contacts to `@source.onmicrosoft.com`, then **remove the domain**.
3. **MigrationWiz:** update the source addresses to `@source.onmicrosoft.com` ← easy to miss.
4. Destination: add the domain, publish the `MS=msXXXXXXXX` TXT value at the public DNS host, then **Verify**.
5. Destination: set the domain as primary UPN/SMTP for users and groups.
6. DNS: MX, Autodiscover CNAME, SPF, **new DKIM CNAMEs** (tenant-specific), then enable DKIM in Defender. Confirm DMARC.
7. Run the **full / delta** pass.

### Phase 4 — Post-cutover
Outlook profiles, mobile mail, OneDrive sync client re-sign-in, Teams sign-in; restore TTLs.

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

## 9. Handover checklist
- [ ] Migration statistics report exported
- [ ] DNS records documented (before/after)
- [ ] App registrations + secrets **deleted** in both tenants after the project
- [ ] Source licenses removed; retirement date agreed
