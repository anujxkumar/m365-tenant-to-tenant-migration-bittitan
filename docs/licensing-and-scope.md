# BitTitan licensing and scope decisions

Licences are the biggest cost lever in a tenant-to-tenant move. Choose them from the **inventory**, not from the user count alone, and check BitTitan's current catalogue (names and bundles change).

## Licence types (as used in planning)
| Licence | Covers | Use when |
|---|---|---|
| **User Migration Bundle** | One user's mailbox, archive and OneDrive (per user, multiple passes) | Most users |
| **Tenant Migration Bundle** | Tenant-level coexistence items alongside user bundles | Projects needing tenant-level features BitTitan ties to this bundle |
| **User Document licence** | Document (OneDrive / file) workload per user | Documents only, no mailbox |
| **Full Collaboration Licence (FCL)** | Teams / SharePoint collaboration workloads (teams, channels, sites) per workload unit | Teams and SharePoint sites with content worth moving |

## Decide per workload
| Question | Data to look at |
|---|---|
| How many Teams/SharePoint sites actually hold content? | Site usage report (storage used, last activity) |
| How big is each one, and how much is **version history**? | Site storage metrics; version history can be most of the size |
| Is history needed, or only current files? | Data owner decision |
| Can small leftovers move by hand? | Size and number of files |

## Example decision (sanitised)
- Licence **three** Teams/SharePoint workloads that hold active, shared content.
- Move the remaining **~1.5 GB** of scattered content **manually** (download/upload by owners, or SharePoint Migration Tool) instead of buying more collaboration licences.
- **Exclude** one **~102 GB** site from the tool migration: most of its size was version history and old content; agree with the owner to move current files only, or archive it.
- Record every exclusion and manual item in the cutover plan, with an owner and a date.

## Checklist before buying
- [ ] Inventory exported: users, mailboxes + archives, OneDrive sizes, sites/teams with size and last activity.
- [ ] Each Teams/SharePoint workload classified: tool / manual / exclude / archive.
- [ ] Version-history decision written down.
- [ ] Licence quote matches the classified list (not "all sites").
- [ ] Manual-migration owners named.
