# Saving the settings

Run this **on the console**, as `pi`, without `sudo`. It only reads the console and writes in this folder.

```bash
cd ~
[ -d Pi5_Handheld_system ] || git clone https://github.com/DTEAM-1/Pi5_Handheld_system.git
cd Pi5_Handheld_system && git pull && python3 backup.py
```

| Option | Adds |
|---|---|
| `--gamelists` | Game lists, favourites and collections. They show the names of your games publicly |
| `--overlays` | RetroArch overlay pictures |

## What it writes

| Folder | Content |
|---|---|
| `settings/rootfs/` | Files at the same path as on the console |
| `settings/manifest/` | Installed RetroPie packages, package versions, values to fill in again |
| `settings/scriptmodules/` | Extra RetroPie modules in use |
| `settings/reference/` | `config.txt` and `cmdline.txt`, to read only. They are never copied back as they are |

It also leaves two files outside the repository: `~/Pi5_Handheld_settings.zip`, and `~/handheld-backup-skipped.txt`, the list of what was left out and why.

## Before publishing

**This repository is public.** The script blanks passwords, tokens and keys, then searches the result for every value it removed. It cannot recognise everything, so read through the changes:

```bash
git add -A settings && git diff --cached --stat
git diff --cached | less
```

Then publish with a GitHub token that has write access to this repository only:

```bash
git commit -m "Update settings" && git push
```
