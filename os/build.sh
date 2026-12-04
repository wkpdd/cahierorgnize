#!/usr/bin/env bash
# Builds the operating system: a live + installable hybrid ISO (BIOS and UEFI,
# Secure Boot, DVD or USB stick), branded from os/config.env.
#
#   sudo os/build.sh                 build (resumes after the last finished stage)
#   sudo os/build.sh --clean         start from zero
#   sudo os/build.sh --from system   redo from a stage: bootstrap | system | apps | iso
#   sudo os/build.sh --from apps     ship a new version of your apps (Hangar): minutes, not hours
#   sudo os/build.sh --only system   run just one stage
#   os/build.sh --docker [...]       build inside a Docker container (any Linux, or
#                                    Windows with Docker Desktop + WSL2): no other tools needed
#
# Where files go: WORK_DIR (default os/work, must be a Linux filesystem: ext4/btrfs/xfs,
# never NTFS or /mnt/c) and OUT_DIR (default os/out, any filesystem, e.g. /mnt/d/dev/myos).
#
# Result: os/out/<id>-<version>-amd64.iso (+ .sha256)
set -euo pipefail

OS_DIR="$(cd "$(dirname "$(readlink -f "${BASH_SOURCE[0]}")")" && pwd)"
REPO_DIR="$(dirname "$OS_DIR")"
# shellcheck source=config.env
source "$OS_DIR/config.env"
WORK="${WORK_DIR:-$OS_DIR/work}"
CHROOT="$WORK/chroot"
ISO_TREE="$WORK/iso"
OUT="${OUT_DIR:-$OS_DIR/out}"
ISO_NAME="${BRAND_ID}-${BRAND_VERSION}-amd64.iso"
STAGES=(bootstrap system apps iso)
# Your apps, built in stage "apps": name;config variable;files to keep;files to leave out;must exist
# (keep/leave out: regular expressions on paths inside the source; empty = all / none)
APPS=(
  'hangar;HANGAR_SOURCE;;^(\.claude|\.github|test|docs|cpod/test)/;package.json main.js'
  'tasks;TASKS_SOURCE;^(linux|windows/Tasks\.Core|i18n)/;/(bin|obj)/;linux/Tasks.Linux windows/Tasks.Core'
  'invoices;INVOICES_SOURCE;^client/;^client/src-tauri/(target|gen)/;client/package.json client/src-tauri/tauri.conf.json'
)
HOST_PACKAGES=(debootstrap squashfs-tools xorriso grub-pc-bin grub-common mtools dosfstools
  librsvg2-bin imagemagick python3 fonts-dejavu-core fonts-noto-core zstd rsync ca-certificates git)

if [[ -t 1 ]]; then B=$'\e[1m' G=$'\e[32m' R=$'\e[31m' C=$'\e[36m' N=$'\e[0m'; else B='' G='' R='' C='' N=''; fi
say() { printf '\n%s==> %s%s\n' "$C$B" "$*" "$N"; }
die() { printf '%serror:%s %s\n' "$R" "$N" "$*" >&2; exit 1; }

# ------------------------------------------------------------------ checks
validate_config() {
  [[ $BRAND_ID =~ ^[a-z][a-z0-9-]{1,30}$ ]] || die "BRAND_ID must be lowercase letters, digits, dashes (got '$BRAND_ID')"
  [[ -n $BRAND_NAME && ${#BRAND_NAME} -le 24 ]] || die "BRAND_NAME must be 1-24 characters"
  [[ $BRAND_NAME != *[\"\'\\\`\$]* ]] || die "BRAND_NAME cannot contain quotes, backslashes, \` or \$"
  local c
  for c in BRAND_ACCENT BRAND_ACCENT2 BRAND_DARK; do
    [[ ${!c} =~ ^#[0-9A-Fa-f]{6}$ ]] || die "$c must look like #2F6BFF (got '${!c}')"
  done
  [[ $SQUASHFS_COMPRESSION == zstd || $SQUASHFS_COMPRESSION == xz ]] || die "SQUASHFS_COMPRESSION: zstd or xz"
}

ensure_host_tools() {
  local missing=() p
  for p in "${HOST_PACKAGES[@]}"; do dpkg -s "$p" >/dev/null 2>&1 || missing+=("$p"); done
  if ((${#missing[@]})); then
    say "installing build tools: ${missing[*]}"
    apt-get update -qq
    DEBIAN_FRONTEND=noninteractive apt-get install -y -qq "${missing[@]}" >/dev/null
  fi
}

# ------------------------------------------------------------------ docker mode
run_in_docker() {
  command -v docker >/dev/null || die "Docker is not installed"
  local image="ubuntu:${UBUNTU_VERSION}" args=() a
  for a in "$@"; do [[ $a == --docker ]] || args+=("$a"); done
  say "building inside a privileged $image container"
  local env_args=()
  for a in http_proxy https_proxy no_proxy HTTP_PROXY HTTPS_PROXY NO_PROXY; do
    [[ -n ${!a:-} ]] && env_args+=(-e "$a=${!a}")
  done
  # Work files live in a Docker volume (a Linux filesystem: required, NTFS cannot hold
  # a Linux system). Only the finished ISO lands in the project folder (or OUT_DIR).
  local out_host=${OUT_DIR:-$OS_DIR/out}
  mkdir -p "$out_host"
  # Apps from local folders: hand each folder to the container, read-only.
  local app var
  for app in "${APPS[@]}"; do
    var=${app#*;}; var=${var%%;*}
    if [[ -n ${!var:-} && -d ${!var} ]]; then
      env_args+=(-v "$(readlink -f "${!var}"):/app-src/${app%%;*}:ro" -e "$var=/app-src/${app%%;*}"
        -e "${var}_LABEL=${!var}")
    else
      env_args+=(-e "$var=${!var:-}")
    fi
  done
  exec docker run --rm --privileged --network host "${env_args[@]}" \
    -v "$REPO_DIR:/src" -v "${BRAND_ID}-build-work:/work" -v "$out_host:/out" \
    -e WORK_DIR=/work -e OUT_DIR=/out ${BUILD_EXTRA_CA:+-e BUILD_EXTRA_CA="$BUILD_EXTRA_CA"} \
    -w /src "$image" \
    bash -c "apt-get update -qq && DEBIAN_FRONTEND=noninteractive apt-get install -y -qq ${HOST_PACKAGES[*]} >/dev/null && os/build.sh ${args[*]}"
}

# ------------------------------------------------------------------ chroot helpers
MOUNTS=()
mount_chroot() {
  local m
  for m in dev dev/pts proc sys run; do mountpoint -q "$CHROOT/$m" && continue
    case $m in
      dev) mount --bind /dev "$CHROOT/dev" ;;
      dev/pts) mount -t devpts devpts "$CHROOT/dev/pts" -o gid=5,mode=620,ptmxmode=666 ;;
      proc) mount -t proc proc "$CHROOT/proc" ;;
      sys) mount -t sysfs sysfs "$CHROOT/sys" ;;
      run)
        mount -t tmpfs tmpfs "$CHROOT/run"
        # /etc/resolv.conf points into /run: give the build the host's DNS (tmpfs, never shipped)
        mkdir -p "$CHROOT/run/systemd/resolve"
        cp -L /etc/resolv.conf "$CHROOT/run/systemd/resolve/stub-resolv.conf"
        cp -L /etc/resolv.conf "$CHROOT/run/systemd/resolve/resolv.conf"
        ;;
    esac
    MOUNTS+=("$CHROOT/$m")
  done
}
umount_chroot() {
  local m
  for m in var/cache/os-build run sys proc dev/pts dev; do
    mountpoint -q "$CHROOT/$m" && umount -l "$CHROOT/$m" || true
  done
}

# Variables handed to scripts running inside the system being built.
chroot_env() {
  local v
  echo PATH=/usr/local/sbin:/usr/local/bin:/usr/sbin:/usr/bin:/sbin:/bin HOME=/root LANG=C.UTF-8
  echo DEBIAN_FRONTEND=noninteractive
  for v in BRAND_NAME BRAND_ID BRAND_VERSION BRAND_CODENAME BRAND_TAGLINE BRAND_URL BRAND_ACCENT \
    BRAND_ACCENT2 BRAND_DARK UBUNTU_SUITE UBUNTU_VERSION UBUNTU_MIRROR UBUNTU_SECURITY_MIRROR LOCALE \
    KEYBOARD_LAYOUT TIMEZONE NODE_MAJOR CODE_EDITOR DESKTOP_LAYOUTS DESKTOP_LAYOUT_VARIANTS \
    INVOICES_API_URL NVIDIA_DRIVER http_proxy https_proxy no_proxy; do
    [[ -n ${!v:-} ]] && printf '%s=%s\n' "$v" "${!v}"
  done
  return 0
}

in_chroot() {
  local envs=()
  mapfile -t envs < <(chroot_env)
  chroot "$CHROOT" /usr/bin/env -i "${envs[@]}" "$@"
}

# A build-only certificate (e.g. a company proxy) must never ship in the ISO.
BUILD_CA_NAME="zz-build-only-ca.crt"
install_build_ca() {
  [[ -n ${BUILD_EXTRA_CA:-} ]] || return 0
  [[ -f $BUILD_EXTRA_CA ]] || die "BUILD_EXTRA_CA=$BUILD_EXTRA_CA not found"
  mkdir -p "$CHROOT/usr/local/share/ca-certificates"
  cp "$BUILD_EXTRA_CA" "$CHROOT/usr/local/share/ca-certificates/$BUILD_CA_NAME"
  [[ -x $CHROOT/usr/sbin/update-ca-certificates ]] && in_chroot update-ca-certificates >/dev/null 2>&1 || true
}
remove_build_ca() {
  [[ -d $CHROOT/usr/local/share/ca-certificates ]] || return 0
  if [[ -f $CHROOT/usr/local/share/ca-certificates/$BUILD_CA_NAME ]]; then
    rm -f "$CHROOT/usr/local/share/ca-certificates/$BUILD_CA_NAME"
    in_chroot update-ca-certificates --fresh >/dev/null 2>&1 || true
  fi
}
assert_no_build_ca() {
  [[ -n ${BUILD_EXTRA_CA:-} ]] || return 0
  python3 - "$BUILD_EXTRA_CA" "$CHROOT" <<'PY' || die "the build-only certificate is still inside the image: refusing to make an ISO"
import glob, os, re, sys
def bodies(text):
    return {re.sub(r"\s+", "", b) for b in re.findall(r"-----BEGIN CERTIFICATE-----(.*?)-----END CERTIFICATE-----", text, re.S)}
secret = bodies(open(sys.argv[1]).read())
root = sys.argv[2]
places = [root + "/etc/ssl/certs/ca-certificates.crt"] + glob.glob(root + "/etc/ssl/certs/*.pem") \
    + glob.glob(root + "/usr/local/share/ca-certificates/**/*", recursive=True)
for p in places:
    if os.path.isfile(p) and bodies(open(p, errors="ignore").read()) & secret:
        print("found in", p)
        sys.exit(1)
PY
  printf '  %s✔%s the build-only certificate is not in the image\n' "$G" "$N"
}

cleanup() {
  local rc=$?
  [[ -d $CHROOT ]] && { remove_build_ca; umount_chroot; }
  ((rc == 0)) || printf '\n%sBuild failed (exit %d).%s Fix the problem and run the same command again: finished stages are kept.\n' "$R" "$rc" "$N" >&2
}

# ------------------------------------------------------------------ stages
stage_bootstrap() {
  say "stage 1/4: minimal Ubuntu $UBUNTU_VERSION ($UBUNTU_SUITE)"
  umount_chroot
  rm -rf "$CHROOT"
  mkdir -p "$CHROOT"
  local script=/usr/share/debootstrap/scripts/$UBUNTU_SUITE
  [[ -e $script ]] || script=/usr/share/debootstrap/scripts/gutsy # every Ubuntu release uses it
  debootstrap --arch=amd64 --components=main,restricted,universe,multiverse \
    --include=ca-certificates,gnupg,curl,locales \
    "$UBUNTU_SUITE" "$CHROOT" "$UBUNTU_MIRROR" "$script"
}

# Files copied from Windows (NTFS, or Docker Desktop's share of it) arrive owned by
# anyone and writable by everyone. In the system that would let any user rewrite
# system files, so: owned by root, folders 755, files 644, scripts (#!) 755.
normalize_perms() { # normalize_perms DIR
  local f
  chown -R root:root "$1"
  find "$1" -type d -exec chmod 755 {} +
  find "$1" -type f -exec chmod 644 {} +
  while IFS= read -r -d '' f; do
    [[ $(head -c2 "$f" 2>/dev/null) == '#!' ]] && chmod 755 "$f"
  done < <(find "$1" -type f -print0)
  return 0
}

render_overlay() { # copy os/rootfs into $1, filling @VARS@ in *.in files
  local dest=$1 f out
  rm -rf "$dest"
  mkdir -p "$dest"
  cp -a "$OS_DIR/rootfs/." "$dest/"
  while IFS= read -r -d '' f; do
    out=${f%.in}
    python3 - "$f" "$out" <<'PY'
import os, re, sys
src, dst = sys.argv[1], sys.argv[2]
text = open(src, encoding="utf-8").read()
def sub(m):
    v = os.environ.get(m.group(1))
    if v is None:
        sys.exit(f"{src}: unknown variable @{m.group(1)}@")
    return v
open(dst, "w", encoding="utf-8").write(re.sub(r"@([A-Z][A-Z0-9_]+)@", sub, text))
PY
    rm "$f"
  done < <(find "$dest" -type f -name '*.in' -print0)
  normalize_perms "$dest"
}

stage_system() {
  say "stage 2/4: the complete system (desktop, installer, apps, branding)"
  [[ -x $CHROOT/usr/bin/apt-get ]] || die "no base system: run with --from bootstrap"

  local stage="$WORK/stage-files"
  rm -rf "$stage"
  mkdir -p "$stage"
  say "generating artwork"
  python3 "$OS_DIR/lib/branding.py" "$OS_DIR" "$stage/branding"
  set -a; source "$OS_DIR/config.env"; set +a
  render_overlay "$stage/rootfs"
  cp "$OS_DIR"/chroot/* "$stage/"
  rsync -a --exclude node_modules --exclude printer-out "$REPO_DIR/windows-lab/" "$stage/windows-lab/"
  normalize_perms "$stage/windows-lab"

  rm -rf "$CHROOT/tmp/build"
  cp -a "$stage" "$CHROOT/tmp/build"
  mount_chroot
  install_build_ca
  in_chroot bash /tmp/build/setup.sh
  remove_build_ca
  rm -rf "$CHROOT/tmp/build"
  umount_chroot
}

snapshot_app() { # snapshot_app NAME DEST: an app's source, from a local folder or a Git URL[#branch]
  local name=$1 dest=$2 entry var keep drop need src label
  for entry in "${APPS[@]}"; do [[ ${entry%%;*} == "$name" ]] && break; done
  IFS=';' read -r _ var keep drop need <<<"$entry"
  src=${!var}
  label=${var}_LABEL
  label=${!label:-$src}
  rm -rf "$dest"
  mkdir -p "$dest"
  if [[ -d $src ]]; then
    # A Windows checkout seen from Linux: ignore its file modes and CRLF line endings,
    # or every file would look changed.
    local g=(git -c safe.directory='*' -c core.fileMode=false -c core.autocrlf=true -C "$src")
    if "${g[@]}" rev-parse --git-dir >/dev/null 2>&1; then
      # The working copy as it is now: committed and new files, never what git ignores
      # (node_modules, dist, secrets), and only the parts the build needs.
      "${g[@]}" ls-files -z --cached --others --exclude-standard |
        grep -zE "${keep:-.}" | grep -zvE "${drop:-^$}" |
        rsync -a --from0 --files-from=- --ignore-missing-args "$src/" "$dest/"
      local dirty=""
      [[ -n $("${g[@]}" status --porcelain) ]] && dirty=", plus uncommitted changes"
      printf '%s (branch %s, commit %s%s)\n' "$label" "$("${g[@]}" branch --show-current)" \
        "$("${g[@]}" rev-parse --short HEAD)" "$dirty" >"$dest/.os-build-source"
    else
      rsync -a --exclude node_modules --exclude dist --exclude .git "$src/" "$dest/"
      echo "$label" >"$dest/.os-build-source"
    fi
  elif [[ $src == *://* || $src == git@* ]]; then
    local url=${src%%#*} ref=""
    [[ $src == *#* ]] && ref=${src#*#}
    rmdir "$dest"
    git clone -q --depth 1 ${ref:+--branch "$ref"} "$url" "$dest"
    printf '%s (commit %s)\n' "$src" "$(git -C "$dest" rev-parse --short HEAD)" >"$dest/.os-build-source"
    rm -rf "$dest/.git"
  else
    die "$var=$src is neither a folder nor a Git URL"
  fi
  local f
  for f in $need; do [[ -e $dest/$f ]] || die "$var=$src does not look like $name (no $f)"; done
  printf '  %s from %s\n' "$name" "$(cat "$dest/.os-build-source")"
}

stage_apps() {
  say "stage 3/4: your apps (code-server, Hangar, Tasks, H47 Invoices)"
  [[ -x $CHROOT/usr/bin/calamares ]] || die "the system is not complete: run with --from system"
  local stage="$WORK/apps-files" app var
  rm -rf "$stage"
  mkdir -p "$stage"
  cp "$OS_DIR/chroot/apps.sh" "$stage/"
  for app in "${APPS[@]}"; do
    var=${app#*;}; var=${var%%;*}
    [[ -n ${!var:-} ]] && snapshot_app "${app%%;*}" "$stage/${app%%;*}"
  done

  rm -rf "$CHROOT/tmp/build"
  cp -a "$stage" "$CHROOT/tmp/build"
  mount_chroot
  # Downloads and compiler output survive between builds here; never in the ISO.
  mkdir -p "$WORK/cache" "$CHROOT/var/cache/os-build"
  mountpoint -q "$CHROOT/var/cache/os-build" || mount --bind "$WORK/cache" "$CHROOT/var/cache/os-build"
  install_build_ca
  in_chroot bash /tmp/build/apps.sh
  remove_build_ca
  rm -rf "$CHROOT/tmp/build"
  umount_chroot
}

stage_iso() {
  say "stage 4/4: the ISO"
  [[ -x $CHROOT/usr/bin/calamares ]] || die "the system is not complete: run with --from system"
  assert_no_build_ca
  umount_chroot
  # Nothing in the system may be writable by every user (sticky folders like /tmp aside).
  local loose
  # (files and folders only: device nodes such as /dev/null are meant to be open to all)
  loose=$(find "$CHROOT" -xdev -perm -0002 \( -type f -o \( -type d ! -perm -1000 \) \) 2>/dev/null | sed "s#^$CHROOT##" | head -20)
  [[ -z $loose ]] || die "writable by everyone, refusing to make an ISO:
$loose"
  printf '  %s✔%s no file or folder is writable by everyone\n' "$G" "$N"
  rm -rf "$ISO_TREE"
  mkdir -p "$ISO_TREE"/{casper,boot/grub,.disk,EFI/boot} "$OUT"

  local kernel initrd
  kernel=$(find "$CHROOT/boot" -maxdepth 1 -name 'vmlinuz-*' | sort -V | tail -1)
  initrd=$(find "$CHROOT/boot" -maxdepth 1 -name 'initrd.img-*' | sort -V | tail -1)
  [[ -f $kernel && -f $initrd ]] || die "kernel or initrd missing in the image"
  cp "$kernel" "$ISO_TREE/casper/vmlinuz"
  cp "$initrd" "$ISO_TREE/casper/initrd"

  # shellcheck disable=SC2016 # dpkg-query's own ${...} syntax
  chroot "$CHROOT" dpkg-query -W --showformat='${Package} ${Version}\n' >"$ISO_TREE/casper/filesystem.manifest"
  du -sx --block-size=1 "$CHROOT" | cut -f1 >"$ISO_TREE/casper/filesystem.size"

  say "compressing the system ($SQUASHFS_COMPRESSION; this is the long part)"
  local comp=(-comp zstd -Xcompression-level 19)
  [[ $SQUASHFS_COMPRESSION == xz ]] && comp=(-comp xz -Xbcj x86)
  mksquashfs "$CHROOT" "$ISO_TREE/casper/filesystem.squashfs" -noappend -b 1M "${comp[@]}" \
    -wildcards -e 'proc/*' 'sys/*' 'dev/*' 'run/*' 'tmp/*' 'var/tmp/*' 'var/cache/apt/archives/*.deb' 'var/cache/os-build/*' \
    -quiet -progress

  printf '%s %s "%s" - Release amd64 (%s)\n' "$BRAND_NAME" "$BRAND_VERSION" "$BRAND_CODENAME" "$(date -u +%Y%m%d)" >"$ISO_TREE/.disk/info"
  : >"$ISO_TREE/.disk/base_installable"
  echo "full_cd/single" >"$ISO_TREE/.disk/cd_type"
  echo "$BRAND_URL" >"$ISO_TREE/.disk/release_notes_url"

  say "boot menus (BIOS + UEFI with Secure Boot)"
  local stage="$WORK/stage-files"
  [[ -d $stage/branding ]] || python3 "$OS_DIR/lib/branding.py" "$OS_DIR" "$stage/branding"
  set -a; source "$OS_DIR/config.env"; set +a
  ISO_LABEL=$(iso_label)
  export ISO_LABEL
  python3 - "$OS_DIR/boot/grub.cfg.in" "$ISO_TREE/boot/grub/grub.cfg" <<'PY'
import os, re, sys
t = open(sys.argv[1], encoding="utf-8").read()
open(sys.argv[2], "w", encoding="utf-8").write(re.sub(r"@([A-Z][A-Z0-9_]+)@", lambda m: os.environ[m.group(1)], t))
PY
  cp -r "$stage/branding/grub-theme" "$ISO_TREE/boot/grub/theme"
  cp /usr/share/grub/unicode.pf2 "$ISO_TREE/boot/grub/unicode.pf2"
  grub-mkfont -s 16 -o "$ISO_TREE/boot/grub/theme/dejavu-16.pf2" /usr/share/fonts/truetype/dejavu/DejaVuSans.ttf
  grub-mkfont -s 24 -o "$ISO_TREE/boot/grub/theme/dejavu-bold-24.pf2" /usr/share/fonts/truetype/dejavu/DejaVuSans-Bold.ttf
  grub-mkfont -s 13 -o "$ISO_TREE/boot/grub/theme/dejavu-13.pf2" /usr/share/fonts/truetype/dejavu/DejaVuSans.ttf

  # BIOS: GRUB core that finds this disc and reads /boot/grub/grub.cfg
  mkdir -p "$ISO_TREE/boot/grub/i386-pc"
  cp /usr/lib/grub/i386-pc/*.mod /usr/lib/grub/i386-pc/*.lst "$ISO_TREE/boot/grub/i386-pc/"
  cat >"$WORK/grub-embed.cfg" <<'EOF'
search --no-floppy --set=root --file /.disk/info
set prefix=($root)/boot/grub
configfile /boot/grub/grub.cfg
EOF
  grub-mkimage -O i386-pc -p /boot/grub -c "$WORK/grub-embed.cfg" -o "$WORK/core.img" \
    biosdisk iso9660 part_msdos part_gpt fat search search_fs_file configfile normal linux echo test
  cat /usr/lib/grub/i386-pc/cdboot.img "$WORK/core.img" >"$ISO_TREE/boot/grub/i386-pc/eltorito.img"

  # UEFI: Microsoft-signed shim -> Canonical-signed GRUB (works with Secure Boot on)
  local shim=$CHROOT/usr/lib/shim/shimx64.efi.signed.latest
  [[ -f $shim ]] || shim=$CHROOT/usr/lib/shim/shimx64.efi.signed
  local grubefi=$CHROOT/usr/lib/grub/x86_64-efi-signed/gcdx64.efi.signed
  [[ -f $shim && -f $grubefi ]] || die "signed shim/grub missing in the image (shim-signed, grub-efi-amd64-signed)"
  cp "$shim" "$ISO_TREE/EFI/boot/bootx64.efi"
  cp "$grubefi" "$ISO_TREE/EFI/boot/grubx64.efi"
  cp "$CHROOT/usr/lib/shim/mmx64.efi" "$ISO_TREE/EFI/boot/mmx64.efi"
  local efiimg="$WORK/efi.img"
  rm -f "$efiimg"
  mkfs.vfat -C -n EFIBOOT "$efiimg" 8192 >/dev/null
  mmd -i "$efiimg" ::/EFI ::/EFI/boot
  mcopy -i "$efiimg" "$ISO_TREE/EFI/boot/bootx64.efi" "$ISO_TREE/EFI/boot/grubx64.efi" "$ISO_TREE/EFI/boot/mmx64.efi" ::/EFI/boot/

  # shellcheck disable=SC2094 # md5sum.txt is excluded from the list
  (cd "$ISO_TREE" && find . -type f ! -name md5sum.txt ! -path './boot/grub/i386-pc/*' -print0 | sort -z | xargs -0 md5sum >md5sum.txt)

  say "writing $ISO_NAME"
  rm -f "$OUT/$ISO_NAME"
  xorriso -as mkisofs -r -V "$ISO_LABEL" -o "$OUT/$ISO_NAME" -J -joliet-long -l -iso-level 3 \
    --grub2-mbr /usr/lib/grub/i386-pc/boot_hybrid.img -partition_offset 16 --mbr-force-bootable \
    -append_partition 2 0xef "$efiimg" -appended_part_as_gpt \
    -c boot.catalog \
    -b boot/grub/i386-pc/eltorito.img -no-emul-boot -boot-load-size 4 -boot-info-table --grub2-boot-info \
    -eltorito-alt-boot -e '--interval:appended_partition_2:all::' -no-emul-boot \
    "$ISO_TREE" 2>&1 | grep -vE '^xorriso : UPDATE|^$' || true
  [[ -s $OUT/$ISO_NAME ]] || die "xorriso did not produce the ISO"
  (cd "$OUT" && sha256sum "$ISO_NAME" >"$ISO_NAME.sha256")
  [[ -n ${SUDO_UID:-} ]] && chown "$SUDO_UID:${SUDO_GID:-$SUDO_UID}" "$OUT" "$OUT/$ISO_NAME" "$OUT/$ISO_NAME.sha256"
  printf '\n%s%s✔ %s%s  (%s)\n' "$G" "$B" "$OUT/$ISO_NAME" "$N" "$(du -h "$OUT/$ISO_NAME" | cut -f1)"
  printf 'Try it:        os/test.sh\nWrite to USB:  see os/README.md\n'
}

iso_label() { # ISO 9660 volume labels: max 32 characters
  local l="${BRAND_NAME} ${BRAND_VERSION} amd64"
  echo "${l:0:32}"
}

# ------------------------------------------------------------------ main
main() {
  local from="" only="" a
  for a in "$@"; do [[ $a == --docker ]] && run_in_docker "$@"; done
  while (($#)); do
    case $1 in
      --clean) from=bootstrap ;;
      --from) from=${2:-}; shift ;;
      --only) only=${2:-}; shift ;;
      -h | --help) awk 'NR>1 && !/^#/{exit} NR>1' "$0"; exit 0 ;;
      *) die "unknown option $1 (see --help)" ;;
    esac
    shift
  done
  validate_config
  case $(stat -f -c %T "$(dirname "$WORK")" 2>/dev/null) in
    v9fs | 9p | fuseblk | ntfs | ntfs3 | vfat | msdos | exfat | smb2 | cifs)
      die "WORK_DIR ($WORK) is on a Windows/network filesystem, which cannot hold a Linux system. Use a folder inside WSL/Linux, e.g. WORK_DIR=\$HOME/myos-work (OUT_DIR may stay on D:)." ;;
  esac
  ((EUID == 0)) || die "run as root: sudo $0 $*   (or: $0 --docker)"
  ensure_host_tools
  mkdir -p "$WORK"
  trap cleanup EXIT

  if [[ -n $from ]]; then
    [[ " ${STAGES[*]} " == *" $from "* ]] || die "--from: one of ${STAGES[*]}"
    local s past=0
    for s in "${STAGES[@]}"; do [[ $s == "$from" ]] && past=1; ((past)) && rm -f "$WORK/.done-$s"; done
  fi
  local s start=$SECONDS
  if [[ -n $only ]]; then
    [[ " ${STAGES[*]} " == *" $only "* ]] || die "--only: one of ${STAGES[*]}"
    "stage_$only"
    touch "$WORK/.done-$only"
    return
  fi
  for s in "${STAGES[@]}"; do
    if [[ -f $WORK/.done-$s ]]; then printf '  %s✔%s stage %s already done\n' "$G" "$N" "$s"; continue; fi
    "stage_$s"
    touch "$WORK/.done-$s"
  done
  printf 'Total time: %d min\n' $(((SECONDS - start) / 60))
}

main "$@"
