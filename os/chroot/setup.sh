#!/bin/bash
# Runs INSIDE the system being built (chroot), started by os/build.sh.
# Turns a minimal Ubuntu into the finished, branded OS.
set -euo pipefail
B=/tmp/build # files from the build: packages.txt, rootfs/, branding/, windows-lab/
say() { printf '\n\e[36;1m--> %s\e[0m\n' "$*"; }
apt_install() { apt-get install -y -o Dpkg::Options::=--force-confnew "$@"; }

# Services must not start inside the chroot.
printf '#!/bin/sh\nexit 101\n' >/usr/sbin/policy-rc.d
chmod +x /usr/sbin/policy-rc.d
trap 'rm -f /usr/sbin/policy-rc.d' EXIT

say "package sources"
rm -f /etc/apt/sources.list
cat >/etc/apt/sources.list.d/ubuntu.sources <<EOF
Types: deb
URIs: $UBUNTU_MIRROR
Suites: $UBUNTU_SUITE $UBUNTU_SUITE-updates $UBUNTU_SUITE-backports
Components: main restricted universe multiverse
Signed-By: /usr/share/keyrings/ubuntu-archive-keyring.gpg

Types: deb
URIs: $UBUNTU_SECURITY_MIRROR
Suites: $UBUNTU_SUITE-security
Components: main restricted universe multiverse
Signed-By: /usr/share/keyrings/ubuntu-archive-keyring.gpg
EOF
echo 'APT::Install-Recommends "true"; APT::Install-Suggests "false";' >/etc/apt/apt.conf.d/90os-brand
# Pins (no snap, Firefox from Mozilla) must exist before anything pulls them in.
mkdir -p /etc/apt/preferences.d /etc/apt/keyrings
cp $B/rootfs/etc/apt/preferences.d/* /etc/apt/preferences.d/
apt-get update
apt_install ca-certificates curl gnupg locales tzdata debconf-utils

say "third-party repositories (Docker, Mozilla, Microsoft)"
fetch_key() { curl -fsSL "$1" | gpg --dearmor --yes -o "/etc/apt/keyrings/$2.gpg"; }
fetch_key https://download.docker.com/linux/ubuntu/gpg docker
cat >/etc/apt/sources.list.d/docker.sources <<EOF
Types: deb
URIs: https://download.docker.com/linux/ubuntu
Suites: $UBUNTU_SUITE
Components: stable
Signed-By: /etc/apt/keyrings/docker.gpg
EOF
fetch_key https://packages.mozilla.org/apt/repo-signing-key.gpg mozilla
cat >/etc/apt/sources.list.d/mozilla.sources <<EOF
Types: deb
URIs: https://packages.mozilla.org/apt
Suites: mozilla
Components: main
Signed-By: /etc/apt/keyrings/mozilla.gpg
EOF
if [[ $CODE_EDITOR == vscode ]]; then
  fetch_key https://packages.microsoft.com/keys/microsoft.asc microsoft
  cat >/etc/apt/sources.list.d/vscode.sources <<EOF
Types: deb
URIs: https://packages.microsoft.com/repos/code
Suites: stable
Components: main
Architectures: amd64
Signed-By: /etc/apt/keyrings/microsoft.gpg
EOF
  # VS Code's installer would add a second copy of its repository: tell it not to.
  echo 'code code/add-microsoft-repo boolean false' | debconf-set-selections
fi
apt-get update

say "locale and time zone"
sed -i "s/^# *\($LOCALE\)/\1/" /etc/locale.gen
grep -q "^$LOCALE" /etc/locale.gen || echo "$LOCALE UTF-8" >>/etc/locale.gen
locale-gen
update-locale LANG="$LOCALE"
ln -sf "/usr/share/zoneinfo/$TIMEZONE" /etc/localtime
echo "$TIMEZONE" >/etc/timezone

say "installing the system (this is big)"
mapfile -t PKGS < <(sed -e 's/#.*//' -e 's/[[:space:]]*$//' $B/packages.txt | grep -v '^$')
[[ $CODE_EDITOR == vscode ]] && PKGS+=(code)
apt_install "${PKGS[@]}"
apt-get purge -y snapd 2>/dev/null || true

say "Node.js"
node_version=$(curl -fsSL https://nodejs.org/dist/index.json | python3 -c '
import json, sys
want = sys.argv[1]
for r in json.load(sys.stdin):
    if (want == "lts" and r["lts"]) or r["version"].startswith("v" + want + "."):
        print(r["version"]); break' "$NODE_MAJOR")
[[ -n $node_version ]] || { echo "no Node.js release for NODE_MAJOR=$NODE_MAJOR" >&2; exit 1; }
tarball="node-$node_version-linux-x64.tar.xz"
curl -fsSLo "/tmp/$tarball" "https://nodejs.org/dist/$node_version/$tarball"
curl -fsSL "https://nodejs.org/dist/$node_version/SHASUMS256.txt" | grep " $tarball\$" | (cd /tmp && sha256sum -c -)
tar -xJf "/tmp/$tarball" -C /usr/local --strip-components=1 --exclude='*/CHANGELOG.md' --exclude='*/LICENSE' --exclude='*/README.md'
rm "/tmp/$tarball"
node --version

say "Flathub"
flatpak remote-add --system --if-not-exists flathub https://dl.flathub.org/repo/flathub.flatpakrepo

say "branding: files"
cp -a $B/rootfs/. /
install -d /usr/share/os-brand
cp -a $B/branding/. /usr/share/os-brand/
# Brand icon available by name (os-release LOGO, menus)
for s in 16 22 24 32 48 64 128 256 512; do
  install -D -m644 "/usr/share/os-brand/logo-$s.png" "/usr/share/icons/hicolor/${s}x${s}/apps/os-brand-logo.png"
done
install -D -m644 /usr/share/os-brand/logo.svg /usr/share/icons/hicolor/scalable/apps/os-brand-logo.svg
gtk-update-icon-cache -q /usr/share/icons/hicolor 2>/dev/null || true

say "branding: system identity"
divert() { # keep our version of a file owned by a package, even after upgrades
  dpkg-divert --quiet --local --rename --add --divert "$1.ubuntu" "$1" || true
}
divert /usr/lib/os-release
cat >/usr/lib/os-release <<EOF
PRETTY_NAME="$BRAND_NAME $BRAND_VERSION"
NAME="$BRAND_NAME"
VERSION_ID="$BRAND_VERSION"
VERSION="$BRAND_VERSION ($BRAND_CODENAME)"
VERSION_CODENAME=$UBUNTU_SUITE
ID=$BRAND_ID
ID_LIKE="ubuntu debian"
HOME_URL="$BRAND_URL"
SUPPORT_URL="$BRAND_URL"
BUG_REPORT_URL="$BRAND_URL"
LOGO=os-brand-logo
UBUNTU_CODENAME=$UBUNTU_SUITE
UBUNTU_VERSION_ID="$UBUNTU_VERSION"
EOF
ln -sf ../usr/lib/os-release /etc/os-release
divert /etc/lsb-release
# DISTRIB_ID stays Ubuntu: PPAs and Ubuntu tools rely on it. People see the description.
cat >/etc/lsb-release <<EOF
DISTRIB_ID=Ubuntu
DISTRIB_RELEASE=$UBUNTU_VERSION
DISTRIB_CODENAME=$UBUNTU_SUITE
DISTRIB_DESCRIPTION="$BRAND_NAME $BRAND_VERSION"
EOF
divert /etc/issue
printf '%s %s \\n \\l\n\n' "$BRAND_NAME" "$BRAND_VERSION" >/etc/issue
divert /etc/issue.net
printf '%s %s\n' "$BRAND_NAME" "$BRAND_VERSION" >/etc/issue.net
echo "$BRAND_ID" >/etc/hostname
cat >/etc/hosts <<EOF
127.0.0.1 localhost
127.0.1.1 $BRAND_ID
::1 localhost ip6-localhost ip6-loopback
EOF
# Ubuntu's login "message of the day" adverts
chmod -x /etc/update-motd.d/10-help-text /etc/update-motd.d/50-motd-news 2>/dev/null || true

say "branding: wallpaper and desktop look"
wp=/usr/share/wallpapers/OSBrand
install -d "$wp/contents/images"
cp /usr/share/os-brand/wallpaper-3840x2160.png "$wp/contents/images/3840x2160.png"
cp /usr/share/os-brand/wallpaper-1920x1080.png "$wp/contents/images/1920x1080.png"
convert /usr/share/os-brand/wallpaper-1920x1080.png -resize 400x225 "$wp/contents/screenshot.png" 2>/dev/null || cp /usr/share/os-brand/wallpaper-1920x1080.png "$wp/contents/screenshot.png"
cat >"$wp/metadata.json" <<EOF
{ "KPlugin": { "Id": "OSBrand", "Name": "$BRAND_NAME", "License": "CC-BY-SA-4.0",
  "Authors": [ { "Name": "$BRAND_NAME" } ] } }
EOF
# Look-and-feel package = Breeze + our wallpaper, start-menu logo and splash.
lnf=/usr/share/plasma/look-and-feel/org.osbrand.desktop
base_lnf=/usr/share/plasma/look-and-feel/org.kde.breeze.desktop
rm -rf "$lnf"
cp -a "$base_lnf" "$lnf"
python3 - "$lnf/metadata.json" "$BRAND_NAME" <<'PY'
import json, sys
p, name = sys.argv[1], sys.argv[2]
m = json.load(open(p))
k = m.setdefault("KPlugin", {})
for key in list(k):
    if key.startswith(("Name[", "Description[")):
        del k[key]
k["Id"] = "org.osbrand.desktop"
k["Name"] = name
k["Description"] = name + " desktop"
json.dump(m, open(p, "w"), indent=2)
PY
defaults="$lnf/contents/defaults"
python3 - "$defaults" <<'PY'
import configparser, sys
p = sys.argv[1]
c = configparser.RawConfigParser(strict=False, delimiters=("=",))
c.optionxform = str
c.read(p)
def put(section, key, value):
    if not c.has_section(section):
        c.add_section(section)
    c.set(section, key, value)
put("Wallpaper", "Image", "OSBrand")
put("kdeglobals][General", "ColorScheme", "BreezeDark")
put("kdeglobals][KDE", "widgetStyle", "Breeze")
put("plasmarc][Theme", "name", "default")
put("ksplashrc][KSplash", "Theme", "org.osbrand.desktop")
with open(p, "w") as f:
    c.write(f, space_around_delimiters=False)
PY
# Start-menu button shows the logo. Plasma builds the default panel from this template
# (the look-and-feel layout just loads it), where the menu is added without a variable.
tpl=/usr/share/plasma/layout-templates/org.kde.plasma.desktop.defaultPanel/contents/layout.js
if [[ -f $tpl || -f $tpl.ubuntu ]]; then
  divert "$tpl"
  [[ -f $tpl ]] || cp -a "$tpl.ubuntu" "$tpl"
fi
for layout in "$tpl" "$lnf"/contents/layouts/*.js; do
  [[ -f $layout ]] || continue
  grep -q 'os-brand-logo' "$layout" && continue
  python3 - "$layout" <<'PY'
import re, sys
p = sys.argv[1]
s = open(p).read()
def add_icon(m):
    name = m.group(1) or "osBrandMenu"
    return (f'var {name} = panel.addWidget("org.kde.plasma.kickoff");\n'
            f'{name}.currentConfigGroup = ["General"];\n'
            f'{name}.writeConfig("icon", "os-brand-logo");')
s2 = re.sub(r'(?:var\s+(\w+)\s*=\s*)?panel\.addWidget\("org\.kde\.plasma\.kickoff"\);?', add_icon, s, count=1)
open(p, "w").write(s2)
PY
done
# Splash screen shown while the desktop loads
splash="$lnf/contents/splash"
if [[ -d $splash ]]; then
  install -d "$splash/images"
  cp /usr/share/os-brand/logo-256.png "$splash/images/os-brand-logo.png"
  sed -i 's#source: *"images/plasma.svgz"#source: "images/os-brand-logo.png"#; s#source: *"images/kde.svgz"#source: "images/os-brand-logo.png"#' "$splash/Splash.qml" || true
fi
cat >/etc/xdg/kdeglobals <<EOF
[KDE]
LookAndFeelPackage=org.osbrand.desktop

[General]
ColorScheme=BreezeDark
AccentColor=$(python3 -c "h='$BRAND_ACCENT'.lstrip('#'); print(','.join(str(int(h[i:i+2],16)) for i in (0,2,4)))")

[Icons]
Theme=breeze-dark
EOF
cat >/etc/xdg/plasmarc <<'EOF'
[Wallpapers]
usersWallpapers=
EOF
cat >/etc/xdg/kscreenlockerrc <<'EOF'
[Greeter][Wallpaper][org.kde.image][General]
Image=/usr/share/wallpapers/OSBrand
EOF
cat >/etc/xdg/ksplashrc <<'EOF'
[KSplash]
Engine=KSplashQML
Theme=org.osbrand.desktop
EOF
# Login screen background
cat >/usr/share/sddm/themes/breeze/theme.conf.user <<'EOF'
[General]
type=image
background=/usr/share/os-brand/login-3840x2160.png
EOF

say "branding: boot splash"
theme=/usr/share/plymouth/themes/os-brand
rm -rf "$theme"
cp -a /usr/share/plymouth/themes/spinner "$theme"
rm -f "$theme"/bgrt-fallback.png "$theme"/watermark.png
cp /usr/share/os-brand/plymouth-watermark.png "$theme/watermark.png"
mv "$theme/spinner.plymouth" "$theme/os-brand.plymouth"
dark=${BRAND_DARK#\#}
sed -i \
  -e "s/^Name=.*/Name=$BRAND_NAME/" \
  -e "s/^Description=.*/Description=$BRAND_NAME boot splash/" \
  -e "s#^ImageDir=.*#ImageDir=$theme#" \
  -e "s/^BackgroundStartColor=.*/BackgroundStartColor=0x$dark/" \
  -e "s/^BackgroundEndColor=.*/BackgroundEndColor=0x$dark/" \
  -e "s/^WatermarkVerticalAlignment=.*/WatermarkVerticalAlignment=.45/" \
  "$theme/os-brand.plymouth"
grep -q '^WatermarkHorizontalAlignment' "$theme/os-brand.plymouth" ||
  sed -i '/^\[two-step\]/a WatermarkHorizontalAlignment=.5\nWatermarkVerticalAlignment=.45' "$theme/os-brand.plymouth"
update-alternatives --install /usr/share/plymouth/themes/default.plymouth default.plymouth "$theme/os-brand.plymouth" 300
update-alternatives --set default.plymouth "$theme/os-brand.plymouth"

say "branding: installed boot menu theme"
gt=/usr/share/grub/themes/os-brand
rm -rf "$gt"
install -d "$gt"
cp -a /usr/share/os-brand/grub-theme/. "$gt/"
grub-mkfont -s 13 -o "$gt/dejavu-13.pf2" /usr/share/fonts/truetype/dejavu/DejaVuSans.ttf
grub-mkfont -s 16 -o "$gt/dejavu-16.pf2" /usr/share/fonts/truetype/dejavu/DejaVuSans.ttf
grub-mkfont -s 24 -o "$gt/dejavu-bold-24.pf2" /usr/share/fonts/truetype/dejavu/DejaVuSans-Bold.ttf
# /boot/grub is where GRUB can read it at boot; copied there on every update-grub.
cat >/etc/grub.d/05_os_brand_theme <<'EOF'
#!/bin/sh
set -e
mkdir -p /boot/grub/themes
rm -rf /boot/grub/themes/os-brand
cp -r /usr/share/grub/themes/os-brand /boot/grub/themes/os-brand
for f in /boot/grub/themes/os-brand/*.pf2; do echo "loadfont $f"; done
EOF
chmod +x /etc/grub.d/05_os_brand_theme

say "live session"
cat >/etc/casper.conf <<EOF
export USERNAME="$BRAND_ID"
export USERFULLNAME="Live session user"
export HOST="$BRAND_ID"
export BUILD_SYSTEM="Ubuntu"
export FLAVOUR="$BRAND_NAME"
EOF

say "installer (Calamares)"
bash $B/calamares.sh

say "users get the right groups (Docker, VMs, serial/USB printers)"
sed -i 's/^#\?EXTRA_GROUPS=.*/EXTRA_GROUPS="users docker libvirt kvm dialout lp lpadmin plugdev"/; s/^#\?ADD_EXTRA_GROUPS=.*/ADD_EXTRA_GROUPS=1/' /etc/adduser.conf

say "windows-lab"
rm -rf /usr/share/os-brand/windows-lab
cp -a $B/windows-lab /usr/share/os-brand/windows-lab
chmod +x /usr/share/os-brand/windows-lab/lab
ln -sf /usr/share/os-brand/windows-lab/lab /usr/local/bin/lab

say "services"
systemctl enable sddm docker containerd libvirtd cups NetworkManager os-brand-live-groups.service os-brand-selftest.service
systemctl set-default graphical.target
systemctl disable ssh 2>/dev/null || true

say "kernel boot image (live boot support)"
update-initramfs -u -k all

say "cleanup"
apt-get autoremove -y --purge
apt-get clean
rm -rf /var/lib/apt/lists/* /tmp/* /var/tmp/* /root/.cache /root/.npm /var/cache/debconf/*-old
rm -f /etc/machine-id /var/lib/dbus/machine-id
: >/etc/machine-id
find /var/log -type f -exec truncate -s0 {} +
rm -f /etc/ssh/ssh_host_*_key*
# host keys are generated on first boot
echo "system ready"
