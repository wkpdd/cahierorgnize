#!/usr/bin/env bash
# Try the OS in a virtual machine, without touching your computer.
#
#   os/test.sh                     boot the ISO in a window (UEFI), like a real PC
#   os/test.sh --bios              same, on an old-style BIOS computer
#   os/test.sh --secureboot        same, with Secure Boot ON (Microsoft keys, like store-bought PCs)
#   os/test.sh --install           boot the ISO with an empty 64 GB virtual disk: run the installer
#   os/test.sh --disk              boot the installed virtual disk (after --install)
#   os/test.sh --selftest          headless automatic check of the live system (prints PASS/FAIL)
#   os/test.sh --screenshots DIR   headless boot, saving pictures of boot menu, splash and desktop
#
# Options: --iso FILE   --ram 8G   --cpus 4
set -euo pipefail
# shellcheck disable=SC2054 # QEMU options are comma-separated on purpose

OS_DIR="$(cd "$(dirname "$(readlink -f "${BASH_SOURCE[0]}")")" && pwd)"
# shellcheck source=config.env
source "$OS_DIR/config.env"
ISO="$OS_DIR/out/${BRAND_ID}-${BRAND_VERSION}-amd64.iso"
VMDIR="$OS_DIR/work/vm"
DISK="$VMDIR/disk.qcow2"
RAM=8G CPUS=4 MODE=window FIRMWARE=uefi SHOTS=""

die() { echo "error: $*" >&2; exit 1; }
while (($#)); do
  case $1 in
    --bios) FIRMWARE=bios ;;
    --secureboot) FIRMWARE=secureboot ;;
    --install) MODE=install ;;
    --disk) MODE=disk ;;
    --selftest) MODE=selftest ;;
    --screenshots) MODE=screenshots; SHOTS=${2:?--screenshots DIR}; shift ;;
    --iso) ISO=$2; shift ;;
    --ram) RAM=$2; shift ;;
    --cpus) CPUS=$2; shift ;;
    -h | --help) sed -n '2,13p' "$0"; exit 0 ;;
    *) die "unknown option $1 (see --help)" ;;
  esac
  shift
done

command -v qemu-system-x86_64 >/dev/null || die "QEMU is missing: sudo apt install qemu-system-x86 ovmf"
[[ $MODE == disk || -f $ISO ]] || die "no ISO at $ISO: build it first (sudo os/build.sh)"
mkdir -p "$VMDIR"

accel=(-accel tcg,thread=multi)
if [[ -r /dev/kvm && -w /dev/kvm ]]; then accel=(-accel kvm -cpu host); else
  echo "note: no KVM here, the VM runs in software emulation (slow, but it works)" >&2
fi

firmware=()
case $FIRMWARE in
  uefi | secureboot)
    code=/usr/share/OVMF/OVMF_CODE_4M.fd vars_src=/usr/share/OVMF/OVMF_VARS_4M.fd
    if [[ $FIRMWARE == secureboot ]]; then
      code=/usr/share/OVMF/OVMF_CODE_4M.secboot.fd vars_src=/usr/share/OVMF/OVMF_VARS_4M.ms.fd
      firmware+=(-global driver=cfi.pflash01,property=secure,value=on)
    fi
    [[ -f $code && -f $vars_src ]] || die "UEFI firmware missing: sudo apt install ovmf"
    vars="$VMDIR/vars-$FIRMWARE.fd"
    [[ -f $vars && $MODE != disk ]] && rm -f "$vars"
    [[ -f $vars ]] || cp "$vars_src" "$vars"
    firmware+=(-drive "if=pflash,format=raw,readonly=on,file=$code" -drive "if=pflash,format=raw,file=$vars")
    ;;
esac
machine=(-machine "q35,smm=$([[ $FIRMWARE == secureboot ]] && echo on || echo off)")

common=("${machine[@]}" "${accel[@]}" "${firmware[@]}" -m "$RAM" -smp "$CPUS"
  -device virtio-rng-pci -nic user,model=virtio-net-pci -device qemu-xhci -device usb-tablet
  -audiodev none,id=snd -device intel-hda -device hda-duplex,audiodev=snd)
cdrom=(-drive "file=$ISO,media=cdrom,readonly=on,if=none,id=cd" -device ide-cd,drive=cd,bootindex=1)

case $MODE in
  window)
    exec qemu-system-x86_64 "${common[@]}" "${cdrom[@]}" -vga virtio -display gtk,zoom-to-fit=on ;;
  install)
    [[ -f $DISK ]] || qemu-img create -f qcow2 "$DISK" 64G >/dev/null
    echo "virtual disk: $DISK. After installing, close the window and run: os/test.sh --disk"
    exec qemu-system-x86_64 "${common[@]}" "${cdrom[@]}" \
      -drive "file=$DISK,if=virtio,format=qcow2" -vga virtio -display gtk,zoom-to-fit=on ;;
  disk)
    [[ -f $DISK ]] || die "no installed disk yet: run os/test.sh --install first"
    exec qemu-system-x86_64 "${common[@]}" -drive "file=$DISK,if=virtio,format=qcow2" -vga virtio -display gtk,zoom-to-fit=on ;;

  selftest)
    # Boot the ISO's own kernel and system, without graphics, and read the
    # results the OS prints on its serial port.
    command -v xorriso >/dev/null || die "xorriso is missing: sudo apt install xorriso"
    xorriso -osirrox on -indev "$ISO" -extract /casper/vmlinuz "$VMDIR/vmlinuz" -extract /casper/initrd "$VMDIR/initrd" >/dev/null 2>&1
    log="$VMDIR/selftest.log"
    echo "booting $(basename "$ISO") headless; serial log: $log (can take a few minutes)"
    timeout "${SELFTEST_TIMEOUT:-3600}" qemu-system-x86_64 "${common[@]}" "${cdrom[@]}" -display none -vga std \
      -kernel "$VMDIR/vmlinuz" -initrd "$VMDIR/initrd" \
      -append "boot=casper console=ttyS0,115200 osbrand.selftest systemd.unit=multi-user.target ---" \
      -serial "file:$log" -no-reboot || true
    grep -a 'SELFTEST' "$log" | sed 's/\r//' || true
    grep -aq 'SELFTEST RESULT: [0-9]* passed, 0 failed' "$log" || { echo "SELF-TEST FAILED (see $log)"; exit 1; }
    echo "SELF-TEST PASSED"
    ;;

  screenshots)
    # Boot through the real boot menu and take pictures along the way.
    mkdir -p "$SHOTS"
    mon="$VMDIR/monitor.sock"
    rm -f "$mon"
    qemu-system-x86_64 "${common[@]}" "${cdrom[@]}" -display none -vga virtio \
      -monitor "unix:$mon,server,nowait" -serial null &
    qpid=$!
    trap 'kill $qpid 2>/dev/null || true' EXIT
    shot() { # shot NAME: save a PNG of the screen
      python3 - "$mon" "$SHOTS/$1.ppm" <<'PY'
import socket, sys, time
s = socket.socket(socket.AF_UNIX); s.connect(sys.argv[1]); time.sleep(.3); s.recv(65536)
s.sendall(f"screendump {sys.argv[2]}\n".encode()); time.sleep(1.5); s.close()
PY
      if command -v convert >/dev/null; then convert "$SHOTS/$1.ppm" "$SHOTS/$1.png" && rm "$SHOTS/$1.ppm"; fi
      echo "  saved $SHOTS/$1"
    }
    IFS=' ' read -r -a times <<<"${SHOT_TIMES:-6 40 120 300 600 900}"
    start=$SECONDS
    for t in "${times[@]}"; do
      while ((SECONDS - start < t)); do kill -0 $qpid 2>/dev/null || die "the VM stopped"; sleep 1; done
      shot "$(printf '%s-%04ds' "$FIRMWARE" "$t")"
    done
    ;;
esac
