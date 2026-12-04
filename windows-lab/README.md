# windows-lab: test on real Windows without leaving Linux

You write code on Linux. One command sends the project to a **real Windows 11** running
on your own computer, runs the tests there and tells you **PASSED ON WINDOWS** or
**FAILED ON WINDOWS**. No cloud and no second PC.

```bash
npm run test:windows
```

How it works:

- **Windows runs in a KVM virtual machine.** KVM is built into Linux and runs Windows at
  near-native speed. The [dockur/windows](https://github.com/dockur/windows) image
  downloads Windows from Microsoft and installs it by itself; you don't click through
  any setup screens.
- **The first boot sets Windows up for testing.** `guest/setup.ps1` installs Node.js and
  an SSH server and trusts a key that only your computer has.
- **`lab test` runs the project in Windows.** It sends your git files (including unsaved
  new files, but not `node_modules`), reinstalls dependencies when `package-lock.json`
  changed, runs the commands and reports pass/fail with timings.
- **Snapshots** let you return to a clean Windows in seconds, like a brand-new customer PC.
- **Real devices** (thermal printer, scanner, cash drawer, label printer, USB serial
  adapter) can be handed to Windows over USB, and Windows uses its own drivers for them.
- **A virtual thermal printer** on Linux receives what Windows prints, so you can test
  receipts without using paper.

What it can't do: prove things it doesn't test. It runs your tests on real Windows. Code
paths that no test covers are still unchecked, so write tests for the Windows-sensitive
parts: file paths, printing, dates and number formats.

---

## 1. One-time setup of your Linux computer

You need:

- A CPU with virtualization turned on in the BIOS (Intel VT-x, or AMD-V/SVM).
- 16 GB of RAM or more (Windows gets 8 GB; you can change that).
- About 60 GB of free disk.

Install **Docker Engine** with the official guide for your distribution:
<https://docs.docker.com/engine/install/>. It includes `docker compose`. Then:

```bash
sudo usermod -aG docker $USER      # then log out and back in

# Fedora
sudo dnf install usbutils freerdp openssh-clients git nodejs
# Ubuntu / Debian
sudo apt install usbutils freerdp3-x11 openssh-client git nodejs
```

Use the Docker **Engine** packages above. Docker *Desktop* on Linux can't give containers
KVM. Then check everything:

```bash
npm run lab -- doctor
```

## 2. Create Windows (once, 20–60 minutes, unattended)

```bash
npm run lab -- up
```

Watch the installation at <http://127.0.0.1:8006>. When the command says **Windows is
ready**, save this clean state:

```bash
npm run lab -- snapshot clean
```

Settings are in `~/.local/share/windows-lab/lab.env`: language, RAM, CPUs, Node.js version.
**Windows is French by default**, because that's what your customers run. A French Windows
exposes real bugs: decimal commas (`7 700,00`), `dd/mm/yyyy` dates, `;` in CSV files and
accents in file names. To test Arabic or English, change `WIN_LANGUAGE`/`WIN_REGION`,
then run `lab destroy` and `lab up` (language is chosen at install).

The Windows disk lives outside this repo, in `~/.local/share/windows-lab`. To put it on a
bigger disk: `export LAB_HOME=/big/disk/windows-lab`.

## 3. Every day

```bash
npm run test:windows                  # the commands in LAB_TEST_CMDS (default: npm test)
npm run lab -- test --fresh           # first go back to the 'clean' snapshot
npm run lab -- test "npm run typecheck" "npm test" "npm run build"
npm run lab -- run npm run build      # one command
npm run lab -- rdp                    # the Windows desktop, to click through your app
npm run lab -- ssh                    # PowerShell in Windows
npm run lab -- down                   # stop Windows, give the RAM back
```

Tip: `alias lab="$PWD/windows-lab/lab"` lets you type `lab test`, `lab rdp`, and so on.

The project is copied to `C:\lab\<project>` in Windows. `node_modules` stays there between
runs, so later runs are fast.

## 4. Snapshots

```bash
lab snapshot clean           # save (Windows shuts down for the copy)
lab snapshot app-installed   # as many as you like
lab reset clean              # go back
lab snapshots                # list
lab snapshot-delete app-installed
```

On btrfs or xfs (Fedora uses btrfs by default), a snapshot is instant and only stores the
changes. Elsewhere it's a full copy, about 25 GB.

## 5. Real devices: printers, thermal printers, scanners, cash drawers

```bash
lab usb                      # list USB devices on this computer
lab usb add 0416:5011        # give this one to Windows (the ID is vendor:product)
lab up                       # apply (Windows restarts)
```

While Windows runs, the device belongs to Windows: install its Windows driver there, as a
customer would. `lab usb remove 0416:5011` and `lab up` give it back to Linux.

Notes:

- Network printers (most receipt printers with Ethernet, port 9100) need no passthrough.
  Windows reaches them through your network like any PC would.
- Don't pass through USB **storage** drives before Windows has finished installing.
- If a device plugged in later doesn't appear in Windows, plug it in before `lab up`.

## 6. The virtual thermal printer

It listens on TCP port 9100, like a network receipt printer. It understands ESC/POS (the
Epson command set nearly every thermal printer uses). It answers the "are you online /
is there paper?" status queries and saves every receipt in `printer-out/`:

| File | Contents |
|---|---|
| `.bin` | The exact bytes received |
| `.txt` | The text |
| `.html` | A picture-like preview |
| `.json` | Everything that was understood (cuts, cash drawer, barcodes, QR) |

```bash
npm run printer:virtual                  # live view: http://127.0.0.1:9101
npm run lab -- printer sample            # send a sample receipt to it, from Linux
```

**Print to it from Windows**, through the real Windows print spooler:

```bash
lab printer                              # adds "Lab Thermal Printer" in Windows
lab printer test                         # Windows prints a test page to it
```

Windows apps can now print to **Lab Thermal Printer**: raw ESC/POS (what POS software
sends) or normal text printing. If nothing arrives, your Linux firewall may block port 9100
from Docker. On Fedora: `sudo firewall-cmd --zone=docker --add-port=9100/tcp`.

Options: `--columns 32` for 58 mm paper, `--code-page cp858` (euro sign) or
`windows-1256` (Arabic), `--port`. Run `node windows-lab/virtual-printer/server.mjs --help`.

To test against a **real** network receipt printer from Linux:
`lab printer sample 192.168.1.50 9100`.

## 7. When something goes wrong

| Problem | What to do |
|---|---|
| `/dev/kvm is missing` | Turn on virtualization in the BIOS. |
| `cannot talk to Docker` | `sudo systemctl start docker`; are you in the `docker` group? |
| Install seems stuck | Watch <http://127.0.0.1:8006>; look at `lab logs`. |
| Ready never comes | In Windows (`lab web`), open `C:\OEM\setup.log`. Fix the cause (usually no internet), then run `C:\OEM\install.bat` as administrator. |
| Out of disk | `lab snapshots`, delete old ones; or move with `LAB_HOME`. |
| Start over completely | `lab destroy`, then `lab up`. |

Security: every port (web view 8006, RDP 3389, SSH 2222) listens on `127.0.0.1` only, so
other computers can't reach this Windows. SSH uses a key generated on your computer
(`~/.local/share/windows-lab/ssh`).

Licensing: Windows runs unactivated, which is fine for testing. If you need activation, put your own licence key in
`WIN_KEY=` in `lab.env` before installing.
