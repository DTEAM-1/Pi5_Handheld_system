#!/usr/bin/env python3
"""Copy into settings/ what could not be recovered if this console were lost.

Run it on the console, as the pi user:  python3 backup.py

Kept:     text settings and scripts that differ from what RetroPie installs.
Left out: games, BIOS, saves, pictures, videos, game lists, themes, caches, logs,
          and every file that RetroPie or an emulator puts back by itself.
Illegal to share (console keys, game or firmware data): never kept.
Removed:  passwords, keys, user names, e-mail, IP and MAC addresses, Wi-Fi names.
The result is then searched again for all of these. Nothing is sent anywhere.
"""
import argparse, datetime, hashlib, ipaddress, os, re, shutil, subprocess, sys, tempfile, zipfile
from collections import Counter

HERE = os.path.dirname(os.path.abspath(__file__))
H = "/home/pi"
RP = "/opt/retropie"

# (path, required). A required path that is missing is reported at the end.
PATHS = [
    (f"{RP}/configs", True),
    (f"{RP}/configs/all/emulationstation/gamelists/retropie/gamelist.xml", False),   # names in the RetroPie menu
    ("/etc/emulationstation/es_systems.cfg", True),
    (f"{RP}/supplementary/emulationstation/scripts/configscripts/mamehotkeys.sh", False),
    (f"{RP}/emulators/mame/plugins/traduction", False),
    (f"{H}/RetroPie/roms/mame/cfg", False),
    (f"{H}/RetroPie/retropiemenu", True),
    (f"{H}/RetroPie/retropiemenu/ecran-sans-fil.sh", True),
    (f"{H}/.asoundrc", False), (f"{H}/.asoundrc.alsa-direct", True), (f"{H}/.asoundrc.pipewire", True),
    (f"{H}/.config/sunshine", True), (f"{H}/.config/pipewire", False), (f"{H}/.config/wireplumber", False),
    (f"{H}/.config/borked3ds-emu", True), (f"{H}/.config/ppsspp", False),
    (f"{H}/.config/dolphin-emu", False), (f"{H}/.config/duckstation", False),
    (f"{H}/.local/share/duckstation", False), (f"{H}/.yabasanshiro", False),
    (f"{H}/traduction-rotation", False),
    (f"{H}/fan.py", True), ("/etc/systemd/system/fan.service", True),
    ("/usr/local/bin/tpa2016-watch.sh", True), ("/etc/systemd/system/tpa2016.service", True),
    ("/etc/systemd/system/traduction-rotation.service", False),
    ("/etc/modules-load.d/i2c-dev.conf", False),
    ("/etc/NetworkManager/conf.d", False),       # not system-connections: Wi-Fi passwords
    ("/etc/asound.conf", False), ("/etc/X11/xorg.conf.d", False), ("/etc/udev/rules.d", False),
]
REFERENCE = ["/boot/firmware/config.txt", "/boot/firmware/cmdline.txt"]

SKIP_DIRS = {"cache", "shadercache", "shader_cache", "shaders", "shaders_glsl", "shaders_slang", "shaders_cg",
             "log", "logs", "dump", "dumps", "nand", "sdmc", "sysdata", "gc", "wii", "memcards", "memcard",
             "saves", "savestates", "states", "statesaves", "sta", "nvram", "nvram_safe", "screenshots",
             "snapshots", "thumbnails", "downloads", "downloaded_media", "downloaded_images", "media",
             "database", "assets", "cores", "cheats", "playlists", "covers", "textures", "credentials",
             "bios", "keys", "themes", "icons", "images", "videos", "manuals", "marquees", "boxart", "fonts", "docs", "doc",
             "overlay", "overlays", "borders", "gamelists", "collections", "__pycache__", ".git"}
GAME_EXT = set("""zip 7z chd iso bin cue img rom nds 3ds cci cxi cia app gba gbc gb nes sfc smc n64 z64 v64 md gen
 sms gg pce ngp ngc ws wsc a26 a52 a78 lnx col int vec adf hdf lha ipf dsk tap tzx t64 d64 crt prg gcm wbfs rvz wad
 cso pbp elf 3dsx axf mgw ctg pk3 pk4 pak grp rff lmp wmv mp4 avi mkv webm mp3 ogg wav flac pdf cbz""".split())
SAVE_EXT = set("srm sav state sta eep fla mpk mcr mcd rtc nv hi dat db sqlite lpl inp".split())
TEXT_EXT = set("""cfg ini conf txt xml json sh py lua opt rmp rules service glslp slangp cgp properties
 yml yaml toml csv list map vdf uae rc keymap mapper vkm vjm gptk layout desktop example alsa-direct pipewire""".split())
PIC_EXT = set("png jpg jpeg gif bmp webp svg ico tga dds ttf otf".split())
DOC = re.compile(r"(licen[cs]e|copying|readme|changelog|authors|credits|news|todo)", re.I)
OLD = re.compile(r"(\.bak|\.avant|\.before|\.orig$|\.old$|\.rp-dist$|\.dpkg-|~$|\.sauv|\.disabled$)", re.I)
# Encryption keys of consoles, firmware and the like: may not be shared
LEGAL_NAME = re.compile(r"(.*(?:aes|prod|title|console|common|dev|disc|game)[ _-]?keys?\b.*|keys?\.(?:txt|ini|json)|seeddb.*|.*\.(?:keys|dkey|rap|tik)|boot9.*|otp.*|.*firmware.*)", re.I)
LEGAL_TEXT = re.compile(r"(slot0x[0-9a-f]{2}key|master_key_[0-9a-f]{2}|header_key|titlekek|aes_kek|bis_key_|common_?key\s*=|generator\s*=\s*[0-9a-f]{32})", re.I)
HEXKEYS = re.compile(r"^\W*[\w ]*[=: ]\s*(?:0x)?[0-9a-f]{32,64}\W*$", re.I | re.M)
PLACEHOLDER = re.compile(r"<?\w*(?:user|name|login)\w*>?:<?\w*pass\w*>?|<?(?:your)?_?pass(?:word)?>?", re.I)
SECRET_FILES = {"amont.txt", "secours.json"}                   # saved as an empty .example
NEVER = re.compile(r".*(sunshine_state\.json|\.pem|\.key|\.p12|\.keys|id_rsa.*|id_ed25519.*|aes_keys\.txt|content_\w*history\w*\.(lpl|txt|json)|\.\w*_history)", re.I)
MAX = 2 * 1024 * 1024

WORD = r"password|(?:scraper|login|user|ss)_?pass|creds|credentials|passwd|passphrase|token|secret|api_?key|private_?key|auth_?key"
USER = r"user_?name|nick_?name|screenscraper\w*user\w*|scraper\w*user\w*|\bssid|e_?mail|mac_?addr\w*|latitude|longitude|birth\w*"
USER_ONLY = rf"(?:(?!{WORD}).)*"      # a user name is blanked, but too common a word to search for
KEY = rf"[\w.\-/ ]*(?:{WORD}|{USER})[\w.\-]*"
RX_CFG = re.compile(rf"^([ \t;#]*(?:{KEY})[ \t]*=[ \t]*)(\"?)([^\"\r\n]*)(\"?)(?=\r?$)", re.I | re.M)
RX_JSON = re.compile(rf"([\"'](?:{KEY})[\"']\s*:\s*)([\"'])((?:(?!\2).)*)(\2)", re.I)
RX_XML = re.compile(rf"(name=\"(?:{KEY})\"\s+value=)(\")([^\"]*)(\")", re.I)
RX_XMLTAG = re.compile(rf"(<(?:{KEY})>)()([^<]+)()(?=</)", re.I)
RX_YAML = re.compile(rf"^(\s*(?:{KEY}):[ \t]+)([\"']?)([^\"'\r\n]+)([\"']?)(?=\r?$)", re.I | re.M)
RX_CODE = re.compile(rf"((?:{WORD})\w*\s*[=:]\s*)([\"'])([^\"'$\s{{}}]{{8,}})([\"'])", re.I)
RX_URL = re.compile(r"([?&](?:key|api_?key|token|pass|password|devpassword|sspassword|ssid|devid)=)()([^&\s\"'<>]+)()", re.I)
RX_UINFO = re.compile(r"(://[^/\s:@\"']+:)()([^@/\s\"'$]+)()(?=@)")
KNOWN = re.compile(r"(ghp_\w{20,}|github_pat_\w{20,}|sk-[\w-]{20,}|AIza[\w-]{30,}|-----BEGIN [A-Z ]*PRIVATE KEY)")
IPV4 = re.compile(r"(?<![\d.])(?:\d{1,3}\.){3}\d{1,3}(?!\.?\d)")
MAC = re.compile(r"(?<![0-9A-Fa-f:])(?:[0-9A-Fa-f]{2}:){5}[0-9A-Fa-f]{2}(?![0-9A-Fa-f:])")
EMAIL = re.compile(r"[\w.+-]+@[\w-]+\.[a-z]{2,}(?:\.[a-z]{2,})?", re.I)


class Backup:
    def __init__(self, root, out, opt):
        self.root, self.out, self.opt = root.rstrip("/"), out, opt
        self.rootfs = os.path.join(out, "rootfs")
        self.removed, self.refill, self.skipped = {}, [], []    # removed: value -> where it was
        self.copied, self.links, self.masked = 0, [], Counter()
        self.done, self.stock = set(), None
        self.my_ips = set(IPV4.findall(self.run("hostname", "-I")))
        # Wi-Fi names known to this console
        self.wifi = {self.run("iwgetid", "-r").strip()}
        for l in self.run("nmcli", "-t", "-f", "TYPE,UUID", "connection", "show").splitlines():
            if "wireless" in l:
                self.wifi.add(self.run("nmcli", "-g", "802-11-wireless.ssid", "connection", "show", l.split(":")[-1]).strip())
        self.wifi |= set(self.opt.wifi or [])
        self.wifi = {w for w in self.wifi if len(w) >= 4 and w.lower() not in ("preconfigured", "wifi", "wlan0", "retropie")}

    # ------------------------------------------------- files RetroPie installs
    def is_stock(self, path, data):
        """True when the same file is installed by RetroPie or by an emulator."""
        dist = self.real(path) + ".rp-dist"
        if os.path.isfile(dist) and open(dist, "rb").read() == data: return True
        if self.stock is None:
            self.stock = {}
            for base in (f"{RP}/emulators", f"{RP}/libretrocores", f"{RP}/ports", f"{RP}/supplementary",
                         f"{H}/RetroPie-Setup/scriptmodules", "/etc/skel"):
                for d, dirs, fs in os.walk(self.real(base)):
                    dirs[:] = [x for x in dirs if x not in (".git", "traduction")]
                    for f in fs:
                        p = os.path.join(d, f)
                        if not os.path.islink(p) and os.path.isfile(p) and os.path.getsize(p) <= MAX:
                            self.stock.setdefault(os.path.getsize(p), []).append(p)
        same = self.stock.get(len(data), [])
        for i, x in enumerate(same):
            if isinstance(x, str):
                try: same[i] = hashlib.sha1(open(x, "rb").read()).digest()
                except OSError: same[i] = b""
        return hashlib.sha1(data).digest() in same

    # ------------------------------------------------------------ personal data
    def mask(self, text, path):
        def ip(m):
            try: a = ipaddress.ip_address(m.group(0))
            except ValueError: return m.group(0)
            if a.is_loopback or a.is_unspecified or a.is_multicast or a.is_reserved or m.group(0).startswith(("0.", "255.")) \
                    or m.group(0) in ("8.8.8.8", "8.8.4.4", "1.1.1.1"): return m.group(0)
            if not a.is_private and m.start() and m.string[m.start() - 1].isalpha(): return m.group(0)     # v1.2.3.4
            self.masked["IP address"] += 1
            if m.group(0) in self.my_ips or "sunshine" in path or "ecran-sans-fil" in path: return "__PI_IP__"
            self.refill.append((path, "an IP address, look for __IP__"))
            return "__IP__"

        def mail(m):
            if m.group(0).lower().startswith(("git@", "anonymous")) or "mymail@" in m.group(0): return m.group(0)
            self.masked["e-mail address"] += 1
            return "__EMAIL__"

        def mac(m):
            if set(m.group(0)) <= set("0:") or m.group(0).lower() == "ff:ff:ff:ff:ff:ff": return m.group(0)
            self.masked["MAC address"] += 1
            self.refill.append((path, "a MAC address, look for __MAC__"))
            return "__MAC__"

        text = MAC.sub(mac, IPV4.sub(ip, text))
        if "/scriptmodules/" not in path: text = EMAIL.sub(mail, text)      # there: authors, already public
        for w in self.wifi:
            if w in text:
                self.masked["Wi-Fi name"] += text.count(w); text = text.replace(w, "__WIFI__")
        return text

    def real(self, p): return self.root + p

    # ---------------------------------------------------------------- secrets
    def scrub(self, text, path):
        code = path.endswith((".sh", ".py", ".lua", ".js"))

        def blank(m):
            key, value = m.group(1), m.group(3).strip()
            name = re.sub(r"[\s=:\"';#<>]+", " ", key).strip()
            if not value or value.lower() in ("true", "false", "yes", "no", "nul", "null", "none", "disabled"):
                return m.group(0)
            if value.lower().startswith("anonymous"): return m.group(0)      # public FTP login
            if re.fullmatch(r"\d{1,2}", value) or name.lower().endswith("\\default"):
                return m.group(0)
            if not re.fullmatch(USER_ONLY, name, re.I) and not PLACEHOLDER.fullmatch(value): self.removed[value] = f"{name} in {path}"
            self.refill.append((path, name[-60:]))
            return m.group(1) + m.group(2) + m.group(4)

        rules = [RX_CODE] if code else [RX_CFG, RX_JSON, RX_XML, RX_XMLTAG]
        if path.endswith((".yml", ".yaml")): rules.append(RX_YAML)
        for rx in rules + [RX_URL, RX_UINFO]:
            text = rx.sub(blank, text)
        return self.mask(text, path)

    def skip(self, path, why): self.skipped.append((why, path))

    # ------------------------------------------------------------------- copy
    def add_file(self, path, dest=None):
        src, name = self.real(path), os.path.basename(path)
        if path in self.done: return
        self.done.add(path)
        ext = name.rsplit(".", 1)[-1].lower() if "." in name.lstrip(".") else ""
        if os.path.islink(src):
            self.links.append((path, os.readlink(src))); return
        if not os.path.isfile(src): return
        if NEVER.fullmatch(name): return self.skip(path, "play history" if "history" in name.lower() else "private")
        if path == "/etc/udev/rules.d/99-com.rules": return self.skip(path, "system file")
        if LEGAL_NAME.fullmatch(name): return self.skip(path, "key or firmware")
        if re.search(r"(^|[_.-])log(\.txt)?$", name, re.I): return self.skip(path, "log")
        if OLD.search(name): return self.skip(path, "old copy")
        if ext in GAME_EXT: return self.skip(path, "game or BIOS")
        if ext in SAVE_EXT: return self.skip(path, "save or database")
        listed = any(p == path for p, _ in PATHS) or dest
        if name == "gamelist.xml" and not listed: return self.skip(path, "game list")
        if ext in PIC_EXT: return self.skip(path, "picture")
        if DOC.match(name) and not listed: return self.skip(path, "documentation")
        if ext and ext not in TEXT_EXT and not listed: return self.skip(path, "not a settings file")
        if os.path.getsize(src) == 0: return self.skip(path, "empty")
        if os.path.getsize(src) > MAX: return self.skip(path, "larger than 2 MB")
        try: data = open(src, "rb").read()
        except PermissionError: return self.skip(path, "not readable")
        dest = dest or self.rootfs + path
        odd = sum(c < 9 or 13 < c < 32 for c in data)
        if odd and (ext not in TEXT_EXT or odd > len(data) // 50): return self.skip(path, "binary")
        if path.startswith(f"{RP}/configs/") and self.is_stock(path, data): return self.skip(path, "installed by RetroPie")
        text = data.decode("latin-1")                        # keeps every byte as it is
        if not path.endswith(".sh") and (LEGAL_TEXT.search(text) or len(HEXKEYS.findall(text)) > 3):
            return self.skip(path, "key or firmware")
        if "/roms/mame/cfg/" in path and name != "default.cfg" and "<port " not in text:
            return self.skip(path, "written by MAME itself")     # counters and volume only, no control settings
        if name in SECRET_FILES:
            for v in re.findall(r"[\w.+@-]{8,}", text):
                if not re.search(r"(https?|\.(net|com|org|space))$", v): self.removed[v] = path
            text = re.sub(r"(:\s*\")[^\"]*(\")", r"\1\2", text) if ext == "json" else RX_URL.sub(r"\1", text)
            for v in re.findall(r"[\w.+@-]{8,}", text): self.removed.pop(v, None)
            self.refill.append((path, "whole file, see the .example next to it"))
            return self.write(dest + ".example", text.encode("latin-1"), src)
        text = self.scrub(text, path)
        self.write(dest, text.encode("latin-1"), src)

    def write(self, dest, data, src):
        os.makedirs(os.path.dirname(dest), exist_ok=True)
        with open(dest, "wb") as f: f.write(data)
        os.chmod(dest, 0o755 if os.access(src, os.X_OK) else 0o644)
        self.copied += 1

    def add(self, path):
        src = self.real(path)
        if os.path.islink(src) or os.path.isfile(src): return self.add_file(path)
        for d, dirs, files in os.walk(src):
            rel = d[len(self.root):]
            keep = []
            for s in sorted(dirs):
                # in configs/ itself, folders such as gc or wii are systems, not caches
                full, low = os.path.join(rel, s), s.lower()
                if os.path.islink(self.real(full)): self.links.append((full, os.readlink(self.real(full))))
                elif low in SKIP_DIRS and rel != f"{RP}/configs": self.skip(full + "/", "cache, save, picture or list folder")
                else: keep.append(s)
            dirs[:] = keep
            for f in sorted(files): self.add_file(os.path.join(rel, f))

    # --------------------------------------------------------------- manifest
    def run(self, *cmd):
        if self.root: return ""
        try: return subprocess.run(cmd, capture_output=True, text=True, timeout=60).stdout
        except (OSError, subprocess.TimeoutExpired): return ""

    def manifest(self):
        man = os.path.join(self.out, "manifest"); os.makedirs(man, exist_ok=True)
        rows, ids = [], []
        for kind in ("supplementary", "emulators", "libretrocores", "ports"):
            base = self.real(f"{RP}/{kind}")
            for mid in sorted(os.listdir(base)) if os.path.isdir(base) else []:
                if not os.path.isdir(os.path.join(base, mid)) or re.search(r"\.(before|pgo|bak|old)", mid): continue
                pkg, info = os.path.join(base, mid, "retropie.pkg"), {}
                if os.path.isfile(pkg):
                    info = dict(re.findall(r'^(\w+)\s*=\s*"([^"]*)"', open(pkg, errors="replace").read(), re.M))
                rows.append("\t".join([kind, mid, info.get("pkg_origin", "unknown"), info.get("pkg_date", "")[:10],
                                       info.get("pkg_repo_commit", "")[:12]]))
                ids.append(mid)
        with open(os.path.join(man, "retropie-packages.tsv"), "w") as f:
            f.write("# type\tid\torigin\tdate\tcommit\n" + "\n".join(rows) + "\n")

        # RetroPie modules that do not come with RetroPie-Setup, only the installed ones
        ext, mods, public = self.real(f"{H}/RetroPie-Setup/ext"), 0, []
        tmp = tempfile.mkdtemp()
        self.run("git", "clone", "-q", "--depth", "1", "https://github.com/Exarkuniv/RetroPie-Extra.git", f"{tmp}/x")
        for repo in sorted(os.listdir(ext)) if os.path.isdir(ext) else []:
            for kind in ("emulators", "libretrocores", "ports", "supplementary"):
                for mid in ids:
                    p = f"{H}/RetroPie-Setup/ext/{repo}/scriptmodules/{kind}/{mid}"
                    dest = os.path.join(self.out, "scriptmodules", kind)
                    if os.path.isfile(self.real(p + ".sh")):
                        up = f"{tmp}/x/scriptmodules/{kind}/{mid}.sh"
                        if os.path.isfile(up) and open(up, "rb").read() == open(self.real(p + ".sh"), "rb").read():
                            public.append(f"{kind}/{mid}"); continue
                        self.add_file(p + ".sh", os.path.join(dest, mid + ".sh")); mods += 1
                        for d, _, fs in os.walk(self.real(p)):
                            for x in fs:
                                q = os.path.join(d, x)
                                self.add_file(q[len(self.root):], os.path.join(dest, mid, os.path.relpath(q, self.real(p))))

        shutil.rmtree(tmp, ignore_errors=True)
        with open(os.path.join(man, "retropie-extra-modules.txt"), "w") as f:
            f.write("# Unchanged modules, taken from github.com/Exarkuniv/RetroPie-Extra by step 30\n")
            f.writelines(x + "\n" for x in sorted(set(public)))

        if not self.root:
            pk = self.run("dpkg-query", "-W", "-f=${Package}\t${Version}\n")
            want = re.compile(r"^(mesa-|libgl1-mesa|libegl-mesa|libglx-mesa|libgbm|pipewire|wireplumber|sunshine|libsdl2|linux-image-rpi|raspi-firmware|rpi-eeprom)")
            open(os.path.join(man, "key-packages.txt"), "w").write("".join(l + "\n" for l in pk.splitlines() if want.match(l)))
            open(os.path.join(man, "apt-manual.txt"), "w").write(self.run("apt-mark", "showmanual"))
        lines = [f"Saved on {datetime.date.today()}"]
        for p, rx in (("/etc/os-release", r'^PRETTY_NAME="(.*)"'), ("/proc/device-tree/model", r"^(.*?)\0?$")):
            if os.path.isfile(self.real(p)):
                m = re.search(rx, open(self.real(p), errors="replace").read(), re.M)
                if m: lines.append(m.group(1).strip("\0"))
        lines.append("Kernel: " + self.run("uname", "-r").strip())
        lines.append("RetroPie-Setup commit: " + self.run("git", "-C", f"{H}/RetroPie-Setup", "log", "-1", "--format=%h %cs").strip())
        for tdir in ("/etc/emulationstation/themes", f"{H}/.emulationstation/themes"):
            for t in sorted(os.listdir(self.real(tdir))) if os.path.isdir(self.real(tdir)) else []:
                url = self.run("git", "-C", f"{tdir}/{t}", "remote", "get-url", "origin").strip()
                lines.append(f"Theme: {t} {RX_UINFO.sub(r'\1', url)}")
        open(os.path.join(man, "system.txt"), "w").write("\n".join(lines) + "\n")
        open(os.path.join(man, "symlinks.tsv"), "w").write("".join(f"{a}\t{b}\n" for a, b in sorted(set(self.links))))
        return len(rows), mods, len(set(public))

    def reference(self):
        for p in REFERENCE:
            if not os.path.isfile(self.real(p)): continue
            text = open(self.real(p), encoding="latin-1").read()
            text = re.sub(r"(PARTUUID=)[\w-]+", r"\1xxxxxxxx-02", text)
            dest = os.path.join(self.out, "reference", os.path.basename(p))
            os.makedirs(os.path.dirname(dest), exist_ok=True)
            open(dest, "w", encoding="latin-1").write(self.scrub(text, p))
        cron = self.run("crontab", "-l")
        if cron.strip():
            open(os.path.join(self.out, "reference", "crontab.txt"), "w").write(self.scrub(cron, "crontab"))

    # ------------------------------------------------------------ final check
    def check(self):
        bad, values = [], [v for v in self.removed if len(v) >= 6]
        for d, _, fs in os.walk(self.out):
            for f in fs:
                p = os.path.join(d, f)
                t = open(p, encoding="latin-1").read()
                left = re.findall(r"(?<![\d.])(?:192\.168|10\.\d+|172\.(?:1[6-9]|2\d|3[01]))\.\d{1,3}\.\d{1,3}(?![\d.])", t)
                left += [w for w in self.wifi if w in t]
                why = f"still holds personal data ({len(left)} places)" if left else "looks like a key" if KNOWN.search(t) else next((f"same value as {self.removed[v]}" for v in values if v in t), "")
                if why: bad.append((p, why))
        for p, _ in bad: os.remove(p)
        return bad


def main():
    ap = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    ap.add_argument("--wifi", action="append", metavar="NAME", help="one more Wi-Fi name to remove")
    ap.add_argument("--root", default="", help=argparse.SUPPRESS)
    ap.add_argument("--out", default=os.path.join(HERE, "settings"), help=argparse.SUPPRESS)
    opt = ap.parse_args()
    if os.geteuid() == 0 and not opt.root: sys.exit("Run it as the pi user, without sudo.")
    if not os.path.isdir(opt.root + RP): sys.exit(f"STOPPED: {RP} not found. Run this on the console.")

    for sub in ("rootfs", "manifest", "reference", "scriptmodules"):
        shutil.rmtree(os.path.join(opt.out, sub), ignore_errors=True)
    b = Backup(opt.root, opt.out, opt)
    for p, _ in PATHS: b.add(p)
    nmod, next_, npub = b.manifest(); b.reference()
    bad = b.check()
    with open(os.path.join(opt.out, "manifest", "to-refill.txt"), "w") as f:
        f.write("# Blanked on purpose. Fill these in again after a restore.\n")
        f.writelines(f"{p}\t{k}\n" for p, k in sorted(set(b.refill)))

    log = os.path.join(os.path.dirname(os.path.abspath(opt.out)), "..", "handheld-backup-skipped.txt")
    log = os.path.normpath(log)
    with open(log, "w") as f: f.writelines(f"{w}\t{p}\n" for w, p in sorted(b.skipped))
    zpath = os.path.join(os.path.dirname(log), "Pi5_Handheld_settings.zip")
    with zipfile.ZipFile(zpath, "w", zipfile.ZIP_DEFLATED) as z:
        z.write(log, "handheld-backup-skipped.txt")        # for review, not part of the repository
        for d, _, fs in os.walk(opt.out):
            for x in sorted(fs): z.write(os.path.join(d, x), os.path.join("settings", os.path.relpath(os.path.join(d, x), opt.out)))

    print(f"\nFiles saved        : {b.copied}")
    print(f"RetroPie packages  : {nmod} listed, {next_} extra modules copied, {npub} unchanged ones left to RetroPie-Extra")
    print(f"Secrets blanked    : {len(set(b.refill))} (see settings/manifest/to-refill.txt)")
    print("Personal data      : " + (", ".join(f"{n} {w}" for w, n in b.masked.most_common()) or "none found") + (" masked" if b.masked else ""))
    print("Left out           : " + (", ".join(f"{n} {w}" for w, n in Counter(w for w, _ in b.skipped).most_common()) or "nothing"))
    print(f"Full list          : {log}")
    for p, req in PATHS:
        if req and not os.path.lexists(opt.root + p): print(f"MISSING            : {p}")
    if bad:
        print("\nREMOVED: these files still held a password or key, so they were not kept:")
        print("\n".join(f"  {p[len(opt.out):]}\n      {why}" for p, why in bad))
    n, size = Counter(), Counter()
    for d, _, fs in os.walk(b.rootfs):
        g = "/".join(d[len(b.rootfs):].split("/")[:7])
        n[g] += len(fs); size[g] += sum(os.path.getsize(os.path.join(d, x)) for x in fs)
    print("\nLargest folders    :  files       KB")
    for g, c in (x for x in n.most_common(25) if x[1]): print(f"  {c:24d} {size[g] // 1024:8d}  {g}")
    priv = [p for w, p in b.skipped if w == "private"]
    if priv:
        print("Left out as private:")
        for g, c in Counter(os.path.dirname(p) for p in priv).most_common(5):
            print(f"  {c:5d}  {g}  (for example {next(os.path.basename(p) for p in priv if os.path.dirname(p) == g)})")
    print("Blanked            :")
    for p, k in sorted(set(b.refill)): print(f"  {k}  in {p}")
    print(f"\nArchive            : {zpath} ({os.path.getsize(zpath) / 1048576:.1f} MB)")
    print("DONE. Look through settings/ before you publish it: the repository is public.")


if __name__ == "__main__":
    main()
