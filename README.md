# hms-mac-setup

Fixes up a freshly set-up Mac: removes CrashPlan and Firefox (the broken
Jamf-installed copies), then installs Firefox, Chrome, VLC, Zoom, Dropbox and
CrashPlan straight from the vendors. Uses only what ships with macOS.

## How to use it (copy and paste)

1. Be logged in as an **admin** on the Mac.
2. Open **Terminal**: press `Cmd + Space`, type `Terminal`, press Enter.
3. Paste this whole block and press Enter:

```
cd ~/Downloads && curl -L -o hms-mac-setup.zip https://github.com/ewood-hms/hms-mac-setup/archive/refs/heads/main.zip && unzip -oq hms-mac-setup.zip && cd hms-mac-setup-main && bash setup.sh
```

4. When it asks for a password, type your Mac's admin password and press Enter.
   Nothing shows while you type. That's normal.
5. Wait a few minutes. At the end it prints **ALL DONE** or **SOMETHING FAILED**.

**Want to look first without changing anything?** Use this instead of `bash setup.sh`:

```
bash setup.sh --dry-run
```

You can run it again at any time. Apps that are already installed are skipped.

## If something goes wrong

- **"SOMETHING FAILED":** run this and send the output to whoever maintains this repo:
  ```
  tail -40 /var/log/mac-setup.log
  ```
- **"command not found" or "not found" right after the download:** the download
  didn't finish. Check your internet and paste the block again.
- **Password not accepted:** the account must be an admin account.
- **CrashPlan asks you to sign in:** that's expected for now. Sign in with your
  work account.

## What's in here

| File | What it does |
|------|--------------|
| `setup.sh`        | The one to run. Removes, then installs. |
| `remove-apps.sh`  | Removes CrashPlan and Firefox, including Firefox profiles. |
| `install-apps.sh` | Downloads, signature-checks and installs the six apps. |

Options for the scripts: `--dry-run` (report only) and, for `remove-apps.sh`,
`--keep-profiles` (keep Firefox bookmarks and logins).

## How installs are checked

Every download's code signature is verified before install, and the signer's
Team ID must match the vendor's (see the top of `install-apps.sh`). If a check
fails, that app is skipped and reported; the others continue. Everything is
logged to `/var/log/mac-setup.log`.

## Status

Tested on one Apple silicon Mac (ADE, "User Approved" MDM):
- Remove CrashPlan, Firefox: works.
- Install Firefox, VLC, CrashPlan: works.
- **Not yet tested from scratch:** Chrome, Zoom, Dropbox (the test Mac already
  had them). The Dropbox Apple silicon link is the likeliest to need a tweak.

## Known limits

- CrashPlan uses the generic installer, so users may need to sign in by hand.
  Silent registration needs the org's `deploy.properties` from the CrashPlan
  console. Never commit that file here.
- If a Jamf policy installs one of these apps, Jamf may put it back at the
  next check-in. MDM-owned profiles and managed apps can't be removed locally.
- Vendor download URLs can change. If an install shows DOWNLOAD FAILED, check
  the URL in `install-apps.sh`.
