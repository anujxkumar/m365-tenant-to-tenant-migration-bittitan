# MigrationWiz projects

## 1. Mailbox project
1. **Go to My Projects → Create project → Mailbox.** Name: `<Client>-Mailboxes` (use an internal code, not the client's name, if the portal is shared).
2. **Source endpoint:** New → *Microsoft 365* → enter the **source** Client ID, Tenant ID and Client Secret from the app registration (not the values from the ConfigureM365Tenant script).
3. **Destination endpoint:** the same with the **destination** values.
4. **Add items:** bulk CSV with source → destination addresses (destination = `user@dest.onmicrosoft.com` until cutover).
5. **Advanced Options**
   - Source/Destination: **Use impersonation to authenticate** ✔
   - Licensing: apply User Migration Bundle licences if purchased
   - Filtering (pre-stage only): *Folder filter* / date filter, e.g. "items older than 30 days" for the first pass
   - Notifications: off for users (send your own comms)
6. **Verify credentials** on 2 users → fix any errors (usually consent not propagated yet; wait 10 minutes).

## 2. Archive project (if archives exist)
Separate project, same endpoints, source/destination set to the archive mailboxes.

## 3. Documents (OneDrive / SharePoint / Teams)
- OneDrive: *Personal Archive / OneDrive* project type per the BitTitan bundle you bought; destination OneDrives must be **provisioned** first (users signed in once, or pre-provisioned with `Request-SPOPersonalSite`).
- SharePoint / Teams sites: *Document* or *Collaboration* project types; pre-create the destination sites and teams with the same library structure.

## 4. Passes
| Pass | When | Setting |
|---|---|---|
| Pilot | T-10 | 2–3 users, full migration |
| Pre-stage | T-7 → T-1 | Pre-stage pass with a date filter (older than N days) |
| Full / delta | After cutover | Full migration; picks up everything not yet copied |
| Retry errors | T+1 | Retry errors on items with failed counts |

## 5. Read the statistics
**Item statistics:** compare source vs destination counts per user. Item failures under 1% are normal (corrupt items, oversized attachments); investigate anything higher.
