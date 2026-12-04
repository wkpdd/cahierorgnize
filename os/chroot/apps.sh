#!/bin/bash
# Runs INSIDE the system being built (chroot), started by os/build.sh (stage "apps").
# Your own applications, kept apart from the base system so that shipping a new
# version of one is a quick rebuild:  sudo os/build.sh --from apps
set -euo pipefail
B=/tmp/build # files from the build: hangar/ (when HANGAR_SOURCE is set)
say() { printf '\n\e[36;1m--> %s\e[0m\n' "$*"; }
apt_install() { apt-get install -y -o Dpkg::Options::=--force-confnew "$@"; }

printf '#!/bin/sh\nexit 101\n' >/usr/sbin/policy-rc.d
chmod +x /usr/sbin/policy-rc.d
trap 'rm -f /usr/sbin/policy-rc.d' EXIT

say "package lists"
apt-get update -qq # the system stage leaves none behind

# ------------------------------------------------------------------ code-server
# VS Code in a browser tab: Hangar's Editor tab runs it.
say "code-server"
cs_tag=$(curl -fsSLI -o /dev/null -w '%{url_effective}' https://github.com/coder/code-server/releases/latest)
cs_version=${cs_tag##*/v}
[[ $cs_version =~ ^[0-9]+\.[0-9]+\.[0-9]+$ ]] || { echo "could not find the latest code-server release (got '$cs_tag')" >&2; exit 1; }
deb="code-server_${cs_version}_amd64.deb"
curl -fsSLo "/tmp/$deb" "https://github.com/coder/code-server/releases/download/v$cs_version/$deb"
apt_install "/tmp/$deb"
rm "/tmp/$deb"
code-server --version | head -1

# ------------------------------------------------------------------ Hangar
if [[ -d $B/hangar ]]; then
  say "Hangar"
  apt_install libsecret-tools # its passwords go to the desktop keyring
  root=/opt/hangar
  app=$root/app
  rm -rf "$root"
  install -d "$root"
  cp -a "$B/hangar" "$app"
  # Files copied from Windows can arrive writable by everyone: only root may change the app.
  chown -R root:root "$app"
  chmod -R u=rwX,go=rX "$app"
  cd "$app"
  # Its backend runs under the system Node, so node-pty is built for that Node.
  npm ci --omit=dev --no-audit --no-fund
  if ! node -e "require('node-pty')" 2>/dev/null; then
    (cd node_modules/node-pty && node /usr/local/lib/node_modules/npm/node_modules/node-gyp/bin/node-gyp.js rebuild)
  fi
  node -e "
    const pty = require('node-pty');
    const t = pty.spawn('/bin/sh', ['-c', 'exit 7'], {});
    t.onExit((e) => { if (e.exitCode !== 7) { console.error('node-pty test failed', e); process.exit(1); } console.log('node-pty works'); process.exit(0); });
    setTimeout(() => { console.error('node-pty test timed out'); process.exit(1); }, 10000);"

  # The window: the same Electron version Hangar is developed against.
  electron_version=$(node -p "require('./package-lock.json').packages['node_modules/electron'].version")
  npm install --prefix "$root/electron" --no-save --no-audit --no-fund "electron@$electron_version"
  el=$root/electron/node_modules/electron
  [[ -x $el/dist/electron ]] || node "$el/install.js"
  [[ -x $el/dist/electron ]] || { echo "Electron $electron_version did not download" >&2; exit 1; }
  # Chromium's sandbox helper must be setuid root (Ubuntu blocks the alternative).
  chown root:root "$el/dist/chrome-sandbox"
  chmod 4755 "$el/dist/chrome-sandbox"

  cat >/usr/local/bin/hangar <<EOF
#!/bin/sh
# Hangar, installed by $BRAND_NAME from $(cat "$app/.os-build-source" 2>/dev/null | head -1)
export CHROME_DESKTOP=hangar.desktop
# XWayland: native Wayland mode started but never showed its window (tested in a VM).
exec $el/dist/electron --ozone-platform=x11 --class=hangar $app "\$@"
EOF
  chmod 755 /usr/local/bin/hangar

  for s in 16 22 24 32 48 64 128 256 512; do
    install -d "/usr/share/icons/hicolor/${s}x${s}/apps"
    rsvg-convert -w "$s" -h "$s" -o "/usr/share/icons/hicolor/${s}x${s}/apps/hangar.png" "$app/build/icon.svg"
  done
  install -D -m644 "$app/build/icon.svg" /usr/share/icons/hicolor/scalable/apps/hangar.svg
  gtk-update-icon-cache -q /usr/share/icons/hicolor 2>/dev/null || true
  cat >/usr/share/applications/hangar.desktop <<'EOF'
[Desktop Entry]
Type=Application
Name=Hangar
GenericName=Project cockpit
Comment=Editor, terminal, Claude, Git and deploy: one bay per project
Exec=hangar %U
Icon=hangar
Terminal=false
Categories=Development;IDE;
Keywords=projects;editor;terminal;git;ftp;deploy;cpanel;
StartupWMClass=hangar
EOF
  echo "Hangar installed: $(head -1 "$app/.os-build-source" 2>/dev/null || echo 'unknown source')"
fi

# Downloads and compiler output kept between builds (build.sh mounts it here; it is
# never part of the ISO). Without it everything still builds, just from scratch.
cache=/var/cache/os-build
mkdir -p "$cache"
export npm_config_cache=$cache/npm NUGET_PACKAGES=$cache/nuget CARGO_HOME=$cache/cargo \
  DOTNET_CLI_HOME=/tmp/dotnet-home DOTNET_CLI_TELEMETRY_OPTOUT=1 DOTNET_NOLOGO=1 DOTNET_SKIP_FIRST_TIME_EXPERIENCE=1

# Tools needed only to compile: installed for the build, marked as removable, and
# removed by the autoremove at the end (whatever an installed app needs at run time stays).
build_deps() {
  local missing=() p
  for p in "$@"; do dpkg -s "$p" >/dev/null 2>&1 || missing+=("$p"); done
  ((${#missing[@]})) || return 0
  apt_install "${missing[@]}"
  apt-mark auto "${missing[@]}" >/dev/null
}

# ------------------------------------------------------------------ Tasks
if [[ -d $B/tasks ]]; then
  say "Tasks"
  command -v dotnet >/dev/null || build_deps dotnet-sdk-10.0
  rm -rf /opt/h47-tasks
  # .NET 10 builds Tasks' net8.0 app; the .NET 8 runtime comes from NuGet, self-contained.
  dotnet publish "$B/tasks/linux/Tasks.Linux" -c Release -r linux-x64 --self-contained \
    -o /opt/h47-tasks -p:DebugType=none -p:BaseOutputPath=/tmp/tasks-bin/ -nologo -v q
  [[ -x /opt/h47-tasks/tasks ]] || { echo "Tasks did not build" >&2; exit 1; }
  chown -R root:root /opt/h47-tasks
  cp "$B/tasks/.os-build-source" /opt/h47-tasks/ 2>/dev/null || true
  cat >/usr/local/bin/tasks <<'EOF'
#!/bin/sh
# Tasks (H47): notes, tasks, money and passwords, synced with your phone and PC.
export DOTNET_BUNDLE_EXTRACT_BASE_DIR="${XDG_CACHE_HOME:-$HOME/.cache}/h47-tasks"
exec /opt/h47-tasks/tasks "$@"
EOF
  chmod 755 /usr/local/bin/tasks
  install -D -m644 "$B/tasks/linux/Tasks.Linux/Assets/tasks.png" /usr/share/icons/hicolor/256x256/apps/h47-tasks.png
  install -D -m644 "$B/tasks/linux/appimage/h47-tasks.desktop" /usr/share/applications/h47-tasks.desktop
  gtk-update-icon-cache -q /usr/share/icons/hicolor 2>/dev/null || true
  echo "Tasks installed: $(head -1 /opt/h47-tasks/.os-build-source 2>/dev/null)"
fi

# ------------------------------------------------------------------ H47 Invoices
if [[ -d $B/invoices/client ]]; then
  say "H47 Invoices"
  build_deps rustc cargo libwebkit2gtk-4.1-dev libayatana-appindicator3-dev librsvg2-dev libssl-dev \
    libsoup-3.0-dev libjavascriptcoregtk-4.1-dev
  export CARGO_TARGET_DIR=$cache/invoices-target
  (
    cd "$B/invoices/client"
    npm ci --no-audit --no-fund
    # Hundreds of crates fetched in parallel can overwhelm the build's DNS: fetch them
    # first, one connection at a time, with retries (they are cached for next time).
    export CARGO_NET_RETRY=10 CARGO_HTTP_MULTIPLEXING=false
    for try in 1 2 3; do
      cargo fetch --manifest-path src-tauri/Cargo.toml && break
      [[ $try == 3 ]] && { echo "could not download the Rust crates" >&2; exit 1; }
      echo "crate download failed, trying again ($try/3)"; sleep 15
    done
    VITE_API_URL="$INVOICES_API_URL" npx --no-install tauri build --bundles deb --ci
  )
  deb=$(ls -t "$CARGO_TARGET_DIR"/release/bundle/deb/*.deb 2>/dev/null | head -1)
  [[ -f $deb ]] || { echo "H47 Invoices did not build a .deb" >&2; exit 1; }
  pkg=$(dpkg-deb -f "$deb" Package)
  dpkg -s "$pkg" >/dev/null 2>&1 && apt-get purge -y "$pkg"
  apt_install "$deb"
  # Favourites and h47 know it as h47-invoices.desktop, whatever the package calls it.
  desk=$(dpkg -L "$pkg" | grep -m1 '^/usr/share/applications/.*\.desktop$' || true)
  if [[ -n $desk && $desk != /usr/share/applications/h47-invoices.desktop ]]; then
    # a diversion moves it now and keeps it moved when the package is upgraded
    dpkg-divert --quiet --local --rename --divert /usr/share/applications/h47-invoices.desktop --add "$desk"
  fi
  echo "H47 Invoices installed: $pkg $(dpkg-deb -f "$deb" Version) from $(head -1 "$B/invoices/.os-build-source" 2>/dev/null)"
fi

say "cleanup"
apt-get autoremove --purge -y
apt-get clean
rm -rf /var/lib/apt/lists/* /tmp/* /var/tmp/* /root/.npm /root/.cache /root/.dotnet /root/.nuget
find /var/log -type f -exec truncate -s0 {} +
echo "apps ready"
