#!/bin/bash
# Runs INSIDE the system being built (chroot), from setup.sh.
# Installs the Colloid icon theme (github.com/vinceliuice/Colloid-icon-theme, GPL-3.0)
# as "Colloid-Teal-Light" and "Colloid-Teal-Dark", folders tinted with the brand
# accent. Only Colloid's icon files are used: its own installer is not run. These
# are the steps it takes for `-t teal` with Plasma extras, the tint swapped for ours.
#   icons-colloid.sh COLOR
set -euo pipefail
COLOR=${1:?accent colour, e.g. #3FB3A2}
REPO=https://github.com/vinceliuice/Colloid-icon-theme.git
COMMIT=ceac6608ecd0e40025cbc2ebbd32bf0e0f4ebc6a # reviewed 2026-12-04; change on purpose only
DEST=/usr/share/icons
NAME=Colloid-Teal

SRC=$(mktemp -d)
trap 'rm -rf "$SRC"' EXIT
git init -q "$SRC"
git -C "$SRC" fetch -q --depth 1 "$REPO" "$COMMIT"
git -C "$SRC" checkout -q FETCH_HEAD

tint_folders() { # the coloured folder set, recoloured from Colloid's blue to ours
  cp -r "$SRC"/notint/*.svg "$1"/places/scalable
  sed -i "s/#60c0f0/$COLOR/gI" "$1"/places/scalable/*.svg
}

# ---- Light: the full set (Dark borrows its large, colourful icons from it)
L=$DEST/$NAME-Light
rm -rf "$L"
mkdir -p "$L"
sed "s/Colloid/$NAME-Light/g" "$SRC"/src/index.theme >"$L"/index.theme
cp -r "$SRC"/src/{actions,apps,categories,devices,emblems,mimetypes,places,status} "$L"
tint_folders "$L"
sed -i "s/#60c0f0/$COLOR/gI" "$L"/apps/scalable/*.svg
cp -r "$SRC"/plasma/* "$L" 2>/dev/null || true
cp -r "$SRC"/links/* "$L"

# ---- Dark: light symbols on dark panels, everything big shared with Light
D=$DEST/$NAME-Dark
rm -rf "$D"
mkdir -p "$D"/{apps,categories,devices,emblems,mimetypes,places,status}
sed "s/Colloid/$NAME-Dark/g; s/^Inherits=.*/Inherits=breeze-dark,hicolor/" "$SRC"/src/index.theme >"$D"/index.theme
cp -r "$SRC"/src/actions "$D"
cp -r "$SRC"/src/apps/{22,symbolic} "$D"/apps
cp -r "$SRC"/src/categories/{22,symbolic} "$D"/categories
cp -r "$SRC"/src/emblems/symbolic "$D"/emblems
cp -r "$SRC"/src/mimetypes/symbolic "$D"/mimetypes
cp -r "$SRC"/src/devices/{16,22,24,32,symbolic} "$D"/devices
cp -r "$SRC"/src/places/{16,22,24,scalable,symbolic} "$D"/places
cp -r "$SRC"/src/status/{16,22,24,32,symbolic} "$D"/status
cp -r "$SRC"/dark/*.svg "$D"/places/scalable
cp -r "$SRC"/plasma/* "$D" 2>/dev/null || true
for d in "$D"/{actions,devices,places,status}/{16,22,24} "$D"/{actions,devices,status}/32 "$D"/apps/22 "$D"/categories/22 \
  "$D"/{actions,apps,categories,devices,emblems,mimetypes,places,status}/symbolic; do
  [[ -d $d ]] && find "$d" -maxdepth 1 -name '*.svg' -type f -exec sed -i 's/#363636/#dedede/g' {} +
done
tint_folders "$D"
cp -r "$SRC"/links/actions/{16,22,24,32,symbolic} "$D"/actions
cp -r "$SRC"/links/devices/{16,22,24,32,symbolic} "$D"/devices
cp -r "$SRC"/links/places/{16,22,24,scalable,symbolic} "$D"/places
cp -r "$SRC"/links/status/{16,22,24,32,symbolic} "$D"/status
cp -r "$SRC"/links/apps/{22,symbolic} "$D"/apps
cp -r "$SRC"/links/categories/{22,symbolic} "$D"/categories
cp -r "$SRC"/links/emblems/symbolic "$D"/emblems
cp -r "$SRC"/links/mimetypes/symbolic "$D"/mimetypes
for p in apps/scalable devices/scalable categories/32 emblems/16 emblems/22 mimetypes/scalable; do
  rm -rf "${D:?}/$p"
  ln -s "../../$NAME-Light/$p" "$D/$p"
done

# ---- HiDPI names, as Colloid does
for t in "$L" "$D"; do
  for d in actions apps categories devices emblems mimetypes places status; do
    ln -sfn "$d" "$t/$d@2x"
    ln -sfn "$d" "$t/$d@3x"
  done
  chown -R root:root "$t"
  find "$t" -type d -exec chmod 755 {} +
  find "$t" -type f -exec chmod 644 {} +
  gtk-update-icon-cache -qf "$t" 2>/dev/null || true
done
echo "Colloid icons installed: $NAME-Light, $NAME-Dark (folders $COLOR, Colloid $COMMIT)"
