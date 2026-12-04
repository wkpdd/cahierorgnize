#!/bin/bash
# Installer configuration: Kubuntu's tested Calamares setup, rebranded and adjusted.
# Runs inside the chroot from setup.sh (environment comes from os/config.env).
set -euo pipefail
cal=/etc/calamares
mod=$cal/modules
br=$cal/branding/os-brand

# Keep our versions of the package's files through upgrades of calamares-settings-*.
divert() {
  dpkg-divert --quiet --local --rename --add --divert "$1.kubuntu" "$1" || true
  cp -a "$1.kubuntu" "$1"
  # Calamares' YAML reader accepts tabs between a key and its value (Kubuntu's
  # welcome.conf has one); Python's, used below to edit these files, does not.
  if [[ $1 == *.conf ]]; then sed -i 's/\t/ /g' "$1"; fi
}
for f in $cal/settings.conf $mod/packages.conf $mod/users.conf $mod/partition.conf $mod/welcome.conf \
  $mod/automirror.conf $mod/before_bootloader_context.conf /usr/bin/calamares-launch-normal; do
  divert "$f"
done

python3 - "$cal/settings.conf" <<'PY'
import sys, yaml
p = sys.argv[1]
s = yaml.safe_load(open(p))
s["branding"] = "os-brand"
# Everything is already installed: no "choose extra apps" page, no Snap seeding.
drop = {"pkgselect", "contextualprocess@pkgselect_action", "contextualprocess@pkgselect_snap_action"}
s["instances"] = [i for i in s["instances"] if i["id"] not in ("pkgselect_action", "pkgselect_snap_action")]
for step in s["sequence"]:
    for k in step:
        step[k] = [m for m in step[k] if m not in drop]
yaml.safe_dump(s, open(p, "w"), sort_keys=False)
PY

# Remove the live-only software from the installed system.
python3 - "$mod/packages.conf" <<'PY'
import sys, yaml
p = sys.argv[1]
s = yaml.safe_load(open(p))
for op in s["operations"]:
    if "remove" in op:
        op["remove"] = [x for x in op["remove"] if x != "kubuntu-installer-prompt"] + ["casper"]
yaml.safe_dump(s, open(p, "w"), sort_keys=False)
PY

# New users: Docker, virtual machines, serial/USB printers and devices work without sudo.
python3 - "$mod/users.conf" <<'PY'
import sys, yaml
p = sys.argv[1]
s = yaml.safe_load(open(p))
groups = s["defaultGroups"]
names = {g if isinstance(g, str) else g["name"] for g in groups}
for g in ("docker", "libvirt", "kvm", "dialout", "lp", "users"):
    if g not in names:
        groups.append({"name": g, "must_exist": False, "system": True})
s["passwordRequirements"]["libpwquality"] = [x for x in s["passwordRequirements"]["libpwquality"] if not x.startswith("badwords")]
yaml.safe_dump(s, open(p, "w"), sort_keys=False)
PY

# btrfs by default: instant snapshots (Timeshift, windows-lab).
python3 - "$mod/partition.conf" "$BRAND_ID" <<'PY'
import sys, yaml
p, brand = sys.argv[1], sys.argv[2]
s = yaml.safe_load(open(p))
s["defaultFileSystemType"] = "btrfs"
for part in s.get("partitionLayout", []):
    if part["mountPoint"] == "/boot":
        part["name"] = f"{brand}_boot"
    elif part["mountPoint"] == "/":
        part["name"] = f"{brand}_root"
yaml.safe_dump(s, open(p, "w"), sort_keys=False)
PY

python3 - "$mod/welcome.conf" "$BRAND_URL" <<'PY'
import sys, yaml
p, url = sys.argv[1], sys.argv[2]
s = yaml.safe_load(open(p))
s.pop("showDonateUrl", None)
s["showSupportUrl"] = url
s["showKnownIssuesUrl"] = False
s["showReleaseNotesUrl"] = False
s["requirements"]["requiredStorage"] = 40
s["requirements"]["requiredRam"] = 2.0
yaml.safe_dump(s, open(p, "w"), sort_keys=False)
PY

sed -i "s/^distribution:.*/distribution: $BRAND_NAME/" "$mod/automirror.conf"

# The bootloader packages are already in the image (Kubuntu installs them from
# a package pool on the disc, which this ISO does not need).
cat >"$mod/before_bootloader_context.conf" <<'EOF'
---
dontChroot: false
timeout: 10
firmwareType:
    efi:     "-/bin/true"
    bios:    "-/bin/true"
EOF

# Launcher: the live user name is ours, not "kubuntu".
sed -i "s/sudo -H -u kubuntu firefox/sudo -H -u $BRAND_ID firefox/" /usr/bin/calamares-launch-normal
sed -i 's#^Exec=.*#Exec=sudo /usr/bin/calamares-launch-normal#' /usr/share/applications/os-brand-install.desktop
# Kubuntu's own "Install Kubuntu" launcher goes: at boot casper copies it onto the
# live desktop whenever the file exists, hidden or not. Diverted, so upgrades keep it away.
f=/usr/share/applications/kubuntu-calamares.desktop
dpkg-divert --quiet --local --rename --add --divert "$f.kubuntu" "$f" || true
rm -f "$f"
for f in /usr/share/applications/calamares-launch-oem.desktop; do
  [[ -f $f ]] && { divert "$f"; printf 'NoDisplay=true\nHidden=true\n' >>"$f"; }
done

# ---- branding
rm -rf "$br"
install -d "$br"
cp /usr/share/os-brand/logo-128.png "$br/logo.png"
cp /usr/share/os-brand/logo-64.png "$br/icon.png"
cp /usr/share/os-brand/wordmark-dark.png "$br/welcome.png"
cat >"$br/branding.desc" <<EOF
---
componentName: os-brand
windowExpanding: normal
windowSize: 1100px,720px
strings:
    productName:         "$BRAND_NAME"
    shortProductName:    "$BRAND_NAME"
    version:             "$BRAND_VERSION"
    shortVersion:        "$BRAND_VERSION"
    versionedName:       "$BRAND_NAME $BRAND_VERSION"
    shortVersionedName:  "$BRAND_NAME $BRAND_VERSION"
    bootloaderEntryName: "$BRAND_NAME"
    productUrl:          "$BRAND_URL"
    supportUrl:          "$BRAND_URL"
images:
    productLogo:         "logo.png"
    productIcon:         "icon.png"
    productWelcome:      "welcome.png"
slideshow:               "show.qml"
slideshowAPI:            1
style:
   SidebarBackground:    "$BRAND_DARK"
   SidebarText:          "#FFFFFF"
   SidebarTextCurrent:   "$BRAND_ACCENT2"
EOF

slide() { # slide TITLE BODY
  cat <<EOF
    Slide {
        Rectangle {
            anchors.fill: parent
            gradient: Gradient {
                GradientStop { position: 0.0; color: "$BRAND_DARK" }
                GradientStop { position: 1.0; color: "$BRAND_ACCENT" }
            }
            Column {
                anchors.centerIn: parent
                width: parent.width * 0.8
                spacing: 18
                Text { width: parent.width; wrapMode: Text.WordWrap; horizontalAlignment: Text.AlignHCenter
                       color: "#ffffff"; font.pixelSize: 30; font.bold: true; text: "$1" }
                Text { width: parent.width; wrapMode: Text.WordWrap; horizontalAlignment: Text.AlignHCenter
                       color: "#dfe6ff"; font.pixelSize: 17; text: "$2" }
            }
        }
    }
EOF
}
{
  cat <<'EOF'
import QtQuick 2.0;
import calamares.slideshow 1.0;

Presentation {
    id: presentation
    Timer { interval: 12000; running: true; repeat: true; onTriggered: presentation.goToNextSlide() }
EOF
  slide "Welcome to $BRAND_NAME" "$BRAND_TAGLINE"
  slide "Ready to code" "Node.js, Git, Docker, VS Code, .NET and Windows cross-compilers are already installed. Open a terminal and start."
  slide "Test on real Windows, from Linux" "Type <b>lab up</b> once, then <b>lab test</b> in any project: it runs on a real Windows machine on this computer."
  slide "Printers and devices" "Printing, scanners, receipt printers and USB devices work out of the box. Run <b>lab printer serve</b> for a virtual receipt printer."
  slide "Undo anything" "Your disk uses btrfs. Timeshift takes system snapshots, so an update gone wrong is one click away from fixed."
  echo "}"
} >"$br/show.qml"
echo "installer configured"
