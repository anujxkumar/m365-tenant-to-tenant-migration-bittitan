# Cutover plan template

| Field | Value |
|---|---|
| Change ID | |
| Window (start / end, time zone) | |
| Go / no-go decision time | |
| Technical lead / client contact / DNS contact | (roles) |

## Pre-checks (T-24 h)
- [ ] Final pre-stage pass complete; error rate < 1%
- [ ] Domain reference scan = 0 objects
- [ ] DNS TTLs lowered (MX, autodiscover) ≥ 24 h ago
- [ ] Destination ready to verify domain (TXT published)
- [ ] User communication sent

## Runbook
| # | Time | Step | Owner | Done | Notes |
|---|---|---|---|---|---|
| 1 | | Remove domain from source | | ☐ | |
| 2 | | Update migration tool source addresses | | ☐ | |
| 3 | | Verify domain in destination | | ☐ | |
| 4 | | Set primary UPN/SMTP in destination | | ☐ | |
| 5 | | DNS: MX / autodiscover / SPF / DKIM / DMARC | | ☐ | |
| 6 | | Delta pass | | ☐ | |
| 7 | | Smoke tests | | ☐ | |

## Smoke tests
- [ ] External → internal mail
- [ ] Internal → external, headers pass
- [ ] New Outlook profile
- [ ] OneDrive / Teams sign-in

## Rollback trigger & steps
Trigger: <condition>. Steps: <list>. Point of no return: <step #>.
