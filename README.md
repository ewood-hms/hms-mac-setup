# hms-mac-setup

Scripts to clean up and finish macOS setup on Macs enrolled through Apple
School Manager / Jamf (ADE), where some Jamf-installed items are broken.

They use only tools that ship with macOS. Nothing extra is installed.

## What's here

| File | What it does |
|------|--------------|
| `remove-apps.sh`  | Removes CrashPlan and Firefox (app, services, receipts, caches, and Firefox profiles). |
| `install-apps.sh` | Installs Firefox, Chrome, VLC, Zoom, Dropbox and CrashPlan from the vendors. |
| `setup.sh`        | Runs `remove-apps.sh`, then `install-apps.sh`. |

## Usage

```
git clone <this repo> && cd hms-mac-setup
sudo ./setup.sh --dry-run    # show what would happen, change nothing
sudo ./setup.sh              # do it
```

Run as a logged-in admin. Each script can also be run on its own, and all are
safe to rerun: apps already in `/Applications` are skipped.

Options:
- `--dry-run` (all scripts): report only.
- `--keep-profiles` (`remove-apps.sh`): keep Firefox profiles. By default they
  are deleted, which suits new installs.

If macOS blocks the scripts after a zip download, run
`xattr -dr com.apple.quarantine .` in the folder.

## How installs are checked

Each download's code signature is verified before install, and the signer's
Team ID must match the vendor's (set at the top of `install-apps.sh`). A
failed check stops that app and reports it; the others continue.

## Logs

Everything is logged to `/var/log/mac-setup.log`. `install-apps.sh` exits
non-zero if any app failed. Apps skipped for lack of a URL are listed in the
summary.

## Status

Tested on one Apple silicon Mac (ADE, "User Approved" MDM):
- Remove: CrashPlan, Firefox. Works.
- Install: Firefox, VLC, CrashPlan. Works.
- **Not yet tested from scratch:** Chrome, Zoom, Dropbox (the test Mac already
  had them). The Dropbox Apple silicon download link is the likeliest to need
  a tweak.

## Known limits

- CrashPlan installs from the generic installer, so users may need to sign in
  by hand. Silent registration needs the org's `deploy.properties` from the
  CrashPlan console; keep that file out of this repo.
- If a Jamf policy installs one of these apps, Jamf may put it back at the
  next check-in. MDM-owned profiles and managed apps can't be removed locally.
- Vendor download URLs can change. If an install fails with DOWNLOAD FAILED,
  check the URL in `install-apps.sh`.
