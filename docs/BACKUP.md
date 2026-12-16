# Saving the settings

Run this **on the console**, as `pi`, without `sudo`. It only reads the console and writes in this folder.

```bash
cd ~
[ -d Pi5_Handheld_system ] || git clone https://github.com/DTEAM-1/Pi5_Handheld_system.git
cd Pi5_Handheld_system && git pull && python3 backup.py
```

It keeps only what could not be found again if the console were lost: my own settings and scripts. Everything else comes back from RetroPie or GitHub.

| Never saved | Why |
|---|---|
| Games, BIOS files, saves | Not for a public repository |
| Console encryption keys, firmware | Illegal to share |
| Pictures, videos, game lists, overlays | Not for a public repository, keep a copy on a USB drive |
| Themes | Reinstalled from GitHub |
| Files identical to the ones RetroPie or an emulator installs | They come back by themselves |
| Caches, logs, documentation | Not needed |

| Removed from the saved files | Replaced by |
|---|---|
| Passwords, keys, user names | nothing (listed in `to-refill.txt`) |
| IP addresses | `__PI_IP__` (filled in again by step 50) or `__IP__` |
| MAC addresses, e-mail addresses, Wi-Fi names | `__MAC__`, `__EMAIL__`, `__WIFI__` |

To remove one more Wi-Fi name: `python3 backup.py --wifi "Name"`.

## What it writes

| Folder | Content |
|---|---|
| `settings/rootfs/` | Files at the same path as on the console |
| `settings/manifest/` | Installed RetroPie packages, package versions, values to fill in again |
| `settings/scriptmodules/` | Extra RetroPie modules in use |
| `settings/reference/` | `config.txt` and `cmdline.txt`, to read only. They are never copied back as they are |

It also leaves two files outside the repository: `~/Pi5_Handheld_settings.zip`, and `~/handheld-backup-skipped.txt`, the list of what was left out and why.

## Before publishing

**This repository is public.** The script removes passwords, keys and personal data, then searches the result for all of it again. It cannot recognise everything, so read through the changes:

```bash
git add -A settings && git diff --cached --stat
git diff --cached | less
```

Then publish with a GitHub token that has write access to this repository only:

```bash
git commit -m "Update settings" && git push
```
