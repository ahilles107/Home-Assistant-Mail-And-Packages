# Local fork

This fork exists to keep a *stable* Mail and Packages install rather than a
current one. HACS no longer manages the integration on the HA instance —
`/config/custom_components/mail_and_packages` is deployed from this repo by
hand, so nothing overwrites it on an upstream release.

Upstream: `moralmunky/Home-Assistant-Mail-And-Packages`
Branch: `local`, based on tag `0.5.21`

## Patches carried

| Commit | What |
|---|---|
| `fix(amazon)` | `_parse_email_date` compared the `Date:` header's UTC date against the local date. At UTC+10, Amazon AU's ~07:00 "Out for delivery" mails resolved to *yesterday* and were all discarded, pinning `amazon_delivering` to 0. |
| `fix(auspost)` | The `auspost_tracking` pattern matched nothing (`{7,10,12}` is not a valid quantifier; the other branch needed a trailing space), so a parcel with both an "on its way" and a "coming today" mail counted twice. |
| `test(amazon)` | Regression test for the timezone case; pins the amazon.de test to a timezone consistent with its fixture mail. |

## Instance configuration that matters

The config entry's `folder` **must** stay `[Gmail]/All Mail`. It is not code —
it lives in the entry options and survives redeploys. With `INBOX`, archiving
a delivery mail makes it vanish from the search and the count drops to 0 on
the next poll, because the integration recomputes from scratch every time.

## Updating to a newer upstream release

```bash
git fetch upstream --tags
git rebase <new-tag>              # resolve conflicts in the patched files
.venv/bin/python -m pytest -q     # must be green; the regression test guards the tz fix
./deploy-local.sh --dry-run
./deploy-local.sh
```

Then restart Home Assistant and check
`sensor.imap_gmail_com_mail_packages_delivering` against what is actually out
for delivery. If a patch has been fixed upstream, drop that commit during the
rebase rather than forcing it through.

## Re-enabling HACS management

Install "Mail and Packages" from HACS again. It overwrites the directory and
takes ownership, discarding these patches.
