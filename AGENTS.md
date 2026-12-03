# Agent instructions — shani-install-media

This file applies to any AI coding assistant working in this repository
(Claude Code, opencode, Kilo Code, Cursor, Aider, or similar). Read this
before editing, and follow the verification steps before calling any change
done.

## Start here (fast path)

This file covers both the rules for changing build/boot logic and a dated
record of every defect found here. Read what your change touches; don't
page through the rest.

**Always read these first:**
- `What this repo is` and `Empirical verification (mandatory)`
- `Environment facts that affect what you can test here` — KVM, caches, and
  what can/can't be tested on this host
- `Required verification for a change to build/boot logic`
- `MANDATORY: Full Test Harness Sequence (non-negotiable)` — not skippable
- `Boundaries`
- `Cross-repo impact — check before calling a fix complete`

**Read when your change touches them:**
- `Testing shani-deploy/gen-efi changes for real`
- `Testing pacman.conf/signing changes` (the `cmd_pacstrap` section)
- `Verifying GUI/desktop changes` and the automated `gui` harness
- the install.sh/configure.sh section (sibling `os-installer-config`)
- `Supply-chain discipline`
- `Host-side fix:` (`run_in_container.sh`)

**Current known issues — read this before you start:**
- `Audit-verified known issues (confirmed present)` — ~386 lines. **Grep it
  for the subsystem you are changing.** Per-bug
  verification methodology lives in `AUDIT-HISTORY.md`.

  This section mixes fixed history with issues that are **still open**,
  including Critical security ones. Grep it for `not fixed`,
  `still open`, and your subsystem name before you touch anything.

**Background reference — skippable, pure survey material:**
- `Before claiming a package/service is "missing"` — a diagnostic checklist
  worth reading whenever something looks absent, since it is a known trap.

**Never skip:** the full harness. A build that "looks right" is not a booted
image.

## What this repo is

The fully automated build system for Shanios — builds Btrfs system images,
optional Flatpak/Snap images, and Secure Boot-signed ISOs for GNOME,
Plasma, COSMIC, niri, kiosk, and headless Server profiles, plus AWS AMIs. Builds
run inside the `shani-builder` Docker container so the host is never
modified. This is also the repo that owns build/boot verification for the
whole OS pipeline — see "Before claiming a package/service is missing"
below before assuming a fix belongs elsewhere.

## Empirical verification (mandatory)

**Reading code is analysis; running code is verification.** A change is not
verified by reading the diff, running `bash -n`, or confirming it "looks
correct." It is verified by observing the actual behavior of the real
thing in the real environment — built, served, deployed, signed, running.
If you haven't seen it work (or fail) for real, it isn't verified.

## Test harness: shani-testbed (use it - and improve it, never invent around it)

The ecosystem's real test harness is the sibling repo **`../shani-testbed`**
(read its `README.md` and `AGENTS.md`). It installs a real ShaniOS image with
the real installer, boots its slots (`systemd-nspawn`, and UEFI + TPM VMs),
runs real deploys and rollbacks, drives GUI apps through their accessibility
tree, and checks web pages in a real headless browser. Every command runs from
`../shani-install-media`, which provides the builder container:

```bash
cd ../shani-install-media
./run_in_container.sh build.sh test <command> ...   # `... test help` lists them all
```

**If the check you need does not exist, add it to shani-testbed - do not invent
around it.** A one-off script in this repo, a scratchpad, or a heredoc piped
into a container is lost when the session ends, and the next agent re-derives
it. Extend the harness instead (see "Extend the harness" in its AGENTS.md):

- an in-slot check -> `shani-testbed/slot-tests/<name>.sh` (`# slot-test-mode: boot`,
  prints `RESULT <name> PASS|FAIL|SKIP` lines), run by `slot-test <slot> <name>`;
- a GUI interaction or assertion -> an `app` action in `lib/app.sh`, or a walk
  through a real app as `app-scripts/<app>.actions`;
- a web check -> `lib/web_client.py`;
- a new way to boot, drive or observe -> a command or option in `lib/`;

each with a negative control (a check that cannot fail is not a check), its
self-test (`tests/run-app-actions.sh`, `tests/run-web-client.sh`, ...), and the
`usage` + README updated. One harness run at a time: disk-touching commands
take `disk/.testbed.lock` and a second run is refused. Plain nspawn boots see
the image's whole `/var`; real boots have an empty tmpfs `/var`
(`systemd.volatile=state`) - use `slot-test --volatile`, or a real UEFI boot
with `iso-install --boot-only --console-exec=CMD`, for anything touching `/var`.

### What to run for this repo

- The mandatory sequence is above. Also: `slot-test <slot> all` and, for
  anything touching `/var`, `slot-test <slot> service-start unit-verify --volatile`;
  `slot-diff` to see what an image change does to a machine; `desktop <slot> --tour`
  for desktop/theme changes; `iso-install --boot-only --console-exec=...` for a
  real UEFI + TPM boot of whatever `install.img` holds.

## This repo builds and boot-tests real OS images — use the real harness

Don't `bash -n` a build script and call it done. `test-env/` is a genuine
test rig: real Btrfs slots, real loop-backed disks, a real received OS
image, real `systemd-nspawn`, and (for boot-level changes) a real UEFI boot
via OVMF. Read `test-env/README.md` in full before touching anything in
`scripts/`, `image_profiles/`, `iso_profiles/`, or `test-env/` itself — it
explains exactly what each command does and why.

**Never enumerate, grep, or read anything under `test-env/disk/` or
`cache/`** — these are build artifacts and loop-mounted images (hundreds of
thousands of files, partly permission-restricted), not source.

## Environment facts that affect what you can test here

- **`test-env/` holds only the shim and outputs (2026-11-15).** The five
  byte-identical duplicates of `shani-testbed/slot-tests/` scripts were
  removed; the harness always ran the testbed copies. `test-env/test.sh` is
  the shim (execs `../shani-testbed/testbed`), `test-env/README.md` a pointer,
  and everything else there is git-ignored run output (`disk/`, `shots/`,
  `mout*/`, sweep JSON). Tests of this repo's own code live in `tests/`
  (`test-boot-failover*.sh`, `test-promote-gate.sh`, `test-dracut-hook-deps.py`);
  harness self-tests stay in shani-testbed. See shani-testbed's README
  "Where each kind of file lives".

- Docker is available; you may also use podman, distrobox, lxd,
  apptainer, or install anything via `apt` if a better tool fits — pick
  what's actually appropriate, don't assume Docker is the only option.
- **There is no `/dev/kvm` on this host** — no hardware-accelerated
  virtualization. `test-env/test.sh qemu` and `build.sh test iso` (full
  UEFI boots via OVMF) work but are very slow under software emulation.
  Prefer the nspawn-based commands (`disk`, `ca`, `bootstrap`, `enter`,
  `upgrade`, `reboot`, `rollback`) for anything that doesn't specifically
  need a full firmware boot — they exercise real `shani-deploy` logic
  without needing virtualization at all. Reserve a full QEMU boot for a
  final check, not the default verification step, and say plainly if you
  skipped one for this reason.
- A real built image usually already exists under `cache/output/<profile>/`
  — check there before spending 30+ minutes on `./build.sh image`.
- **`cache/pacman_cache/` is a ~6.0G pacman package cache (4343 files) and the
  largest in the workspace — reuse it, and know it is not private to this
  repo.** `run_in_container.sh` already mounts it at `/var/cache/pacman`, so
  every `./run_in_container.sh build.sh test …` run installs from it. It
  covers the full KDE Plasma stack (`kwin`, `plasma-workspace`,
  `plasma-desktop`, `dolphin`, `konsole`, `yakuake`, `kvantum`, `breeze-gtk`,
  `kde-gtk-config`) plus `xorg-server-xvfb`, `xdotool`, `imagemagick` and
  `fish`. The sibling `shani-pkgbuilds/cache/pacman_cache/pkg` (~3.2G) is
  complementary — this one has `xorg-server-xvfb`/`xdotool` and that one does
  not, so **mount both** when some other harness needs the union (symlink the
  two `pkg/` dirs together; do not copy). Measured 2026-09-26: mounting the
  caches cut a from-scratch Plasma install from ~2G of downloads to 681 MiB.
  Anything that runs `pacman -S` in an ad-hoc container should mount it too.
- When verifying changes here, run the whole `suite`/harness sequence in
  **one** container invocation rather than one per step, and mount any output
  path you want to keep — a `--rm` container discards whatever it wrote to
  its own `/tmp`.

## If you have Superpowers / oh-my-opencode / ultrawork / similar available

If your environment provides Claude Code's **Superpowers** plugin (TDD,
debugging, and verification-discipline skills), OpenCode's
**oh-my-opencode** (parallel/async subagents, LSP/AST tooling), an
**ultrawork**-style high-autonomy parallel execution mode, or an
equivalent skill/subagent framework in whatever tool you're running as —
use its parallel-subagent capability to run independent `test-env`
sessions concurrently (e.g. one profile's `bootstrap`→`enter` cycle while
another checks a `pkgbuilds`/`os-installer-config` change) instead of
serializing everything through one slow container session. Don't let a
skill framework's plan-and-report output substitute for actually running
the harness commands below — and given there's no `/dev/kvm` here, use any
parallelism you have to offset the lack of hardware acceleration rather
than trying to make a single QEMU boot faster.

## Required verification for a change to build/boot logic

```bash
./run_in_container.sh build.sh test ca
./run_in_container.sh build.sh test bootstrap -p <profile> -d latest
# ... exercise whatever you changed via `enter`, `upgrade`, `reboot`,
#     `rollback`, `install`, `configure` as applicable — see the command
#     table in test-env/README.md ...
./run_in_container.sh build.sh test clean   # always, when done
```

`bootstrap` runs the REAL `install.sh`+`configure.sh` from the sibling
`os-installer-config` checkout (plus one genuinely test-only step:
trust-anchoring this session's throwaway CA into both slots) — it no
longer needs a separate `disk` step first; that command sets up a
different, faster fabricate-only disk pair (`root.img`/`esp.img`)
`bootstrap` doesn't touch anymore (it creates and uses its own
`install.img`, exactly like a real install would).

## 🧪 MANDATORY: Full Test Harness Sequence (non-negotiable)

**You MUST run the full test harness. Do not skip it. Do not substitute
static checks for it. Do not say "this should work" without evidence.**

Every change to build/boot/deploy logic must be verified with the real
test harness. This is the ONLY way to prove things actually work.

### The complete test sequence (run ALL of these)

```bash
# 1. Clean any stale loop devices from previous sessions
./run_in_container.sh build.sh test clean

# 2. Generate throwaway CA + leaf cert
./run_in_container.sh build.sh test ca

# 3. Bootstrap: REAL install.sh + configure.sh into @blue/@green
./run_in_container.sh build.sh test bootstrap -p gnome -d latest

# 4. REAL deploy (download → SHA256+GPG verify → extract → UKI sign → boot entry write)
#    --local-src overlays the sibling shani-deploy checkout's current scripts
./run_in_container.sh build.sh test upgrade --local-src=/opt/shani-deploy/scripts

# 5. REAL rollback
./run_in_container.sh build.sh test rollback --local-src=/opt/shani-deploy/scripts

# 6. ALWAYS clean up when done
./run_in_container.sh build.sh test clean
```

### What each step actually proves

| Step | Proves |
|------|--------|
| `clean` | No stale loop devices break the next run |
| `ca` | Test CA + leaf cert generation works |
| `bootstrap` | install.sh + configure.sh produce a bootable slot with signed EFI |
| `upgrade` | shani-deploy does download → verify → extract → UKI sign → boot entry write |
| `rollback` | Snapshot + restore mechanism works |
| `clean` | Loop devices released, no resource leaks |

### Prerequisites

- Docker must be running (`docker info`)
- The `shani-builder` Docker image must be built (`shrinivasvkumbhar/shani-builder:latest`)
- Pre-built images should exist at `cache/output/<profile>/` — check there first
- No `/dev/kvm` on this host — QEMU boots are very slow, use nspawn commands

### If a step fails

Do NOT skip it. Do NOT say "it probably works." Investigate the failure:
- Check the log file referenced in the error
- Run the step again with verbose output
- If it's a stale loop device issue, run `clean` first
- If it's a corrupted cached package, the error will say so explicitly

If two consecutive `run_in_container.sh` invocations show a stale loop
device attached to `root.img`/`esp.img`/`install.img` (`losetup -a`),
that's a known harness quirk from separate `--rm`'d containers not
detaching each other's loop devices — `_ensure_disk_attached`/
`_ensure_install_attached` should self-heal this; if it doesn't, that's a
regression in the harness itself, not something to work around by hand
every time.

## Testing shani-deploy/gen-efi changes for real

`run_in_container.sh` bind-mounts the sibling `shani-deploy` checkout
read-only at `/opt/shani-deploy` (same optional, no-op-if-missing
convention as `/opt/os-installer-config` below; override with
`SHANIOS_TEST_DEPLOY_HOST_DIR`). Pass `--local-src=/opt/shani-deploy/scripts`
to `enter`/`upgrade`/`verify-boot`/`desktop` to overlay that checkout's
*current* scripts and systemd units onto the slot — not a hand-copied
snapshot that drifts, and not whatever got baked into the image at build
time. `upgrade` calls `shani-deploy` directly (not through the retired
`shani-update` wrapper, which needed a real display to open its progress
terminal) with `--force
--channel latest --skip-self-update`, so it drives a REAL, complete deploy
(download → SHA256+GPG verify → extract → UKI generation/signing →
boot-entry write), not just a dry-run of the approval flow:

```bash
./run_in_container.sh build.sh test bootstrap -p gnome -d latest
./run_in_container.sh build.sh test upgrade --local-src=/opt/shani-deploy/scripts
```

Downloaded update images are cached at a host-persistent path
(`cache/download_cache/`, bind-mounted over the slot's `/data/downloads`)
so a repeat run — or even a fresh `bootstrap` that wipes `install.img`
entirely — doesn't force a multi-GB re-download of the same real image.

## Testing pacman.conf/signing changes: `cmd_pacstrap`

Don't trust a `pacman.conf` / `SigLevel` / keyring change by reading it —
`test-env/test.sh` has a real, first-class command for this:

```bash
./run_in_container.sh build.sh test pacstrap -p <profile> [extra-pkg ...]
```

This runs a genuine `pacstrap` into a throwaway root using that profile's
actual `image_profiles/<profile>/pacman.conf`, so it proves the builder's
keyring really satisfies that profile's `SigLevel` against real packages
and real signatures — not just that the file parses. Defaults to
installing `base`; pass extra package names (e.g. `shani-core`, `flatpak`,
`podman`) to exercise a deeper slice of a profile's real dependency set
through the same real signature-verification path. This is what verified
the `SigLevel = Required` fix above — a live run against `gnome` completed
with all 14 post-install hooks firing and a real signature-verified
`/usr/bin/bash` on disk.

This is the standard pattern for this repo now: any future change to a
profile's `pacman.conf`, keyring, or `SigLevel` should be verified with
`cmd_pacstrap` before being called done, the same way build/boot logic
changes are verified with `disk`/`bootstrap`/`enter` above.

**Why this, and not driving podman/distrobox/flatpak/snap/apptainer/lxd
directly:** those are real upstream projects Shanios ships as packages
(`shani-core`'s `depends=()`), each with its own test suite — this harness
isn't the place to re-verify that Podman itself can run a container. What
*is* this repo's job is confirming those packages install and get enabled
correctly from a profile's real package list, which is exactly what
`cmd_pacstrap` (the install) plus each package's own `.install`
`post_install`/`post_upgrade` hooks (the enablement — see "Before claiming
a package/service is missing" below) already cover. `systemd-nspawn`
(`cmd_enter`) and `qemu`/OVMF (`cmd_qemu`, `cmd_iso`) are this harness's two
real *execution* layers; docker/podman are already the **outer**
orchestration layer via `run_in_container.sh`'s own runtime detection.
AppImage isn't a systemd-managed package at all, so there's nothing at this
layer to verify for it.

## Verifying GUI/desktop changes: `desktop`, `watch`, `qemu --vnc`

Three commands answer "does a GUI app or theme change actually render",
without a distrobox dependency:

- **`desktop <blue|green> [--exec="cmd"] [--out=<file.png>]`** — real
  desktop verification via nspawn, no VM. Boots the slot for real (`--boot`,
  so `systemd-logind` genuinely exists — a plain non-`--boot` `enter`
  crashed gnome-shell's own JS init on a missing logind connection when this
  was tried first), `nsenter`'s into the live container once it settles,
  and runs a controlled `gnome-shell --headless --virtual-monitor=WxH`
  session — proven live to start a real Wayland compositor with a
  software/surfaceless renderer, no GPU needed. `--exec` runs a command
  inside that session (e.g. flip a theme setting) before screenshotting via
  GNOME Shell's own D-Bus `org.gnome.Shell.Screenshot` API. Only GNOME is
  proven end-to-end — Plasma/Cosmic would need `kwin_wayland --virtual` /
  cosmic-comp's own headless mode in the same recipe.
  - **Known intermittent issue, not yet root-caused:** two runs in a row
    stalled silently right after "Locating the container's init PID..."
    with no further progress output, yet the console log confirmed the
    real boot underneath completed fine (reached the login prompt) both
    times — the *wrapper's* own logging/leader-detection path went dark
    before the 30s graceful-shutdown grace elapsed and force-killed. A
    synthetic repro of the `pgrep -P` mechanism worked fine, and a separate
    run right before this one succeeded completely end-to-end (real boot →
    nsenter → headless gnome-shell → screenshot attempt), so the mechanism
    itself isn't fundamentally broken — likely either host resource
    pressure from several repeated real `--boot` cycles in one sitting, or
    an output-buffering quirk. If you hit this, retry after a `clean`; if
    it becomes reproducible, add timestamped heartbeat logging with
    explicit flushes to the wait loops to disambiguate "hung" from "output
    lost" before investigating further.
  - **Real risk found live, now guarded against:** an *outer* wrapper
    (a CI timeout, an impatient `timeout N` around the whole invocation)
    cutting this off before its own `--timeout` plus ~30s grace elapses
    hard-kills a REAL, live systemd instance mid-write to a REAL btrfs
    filesystem — one run during development left **both** `@blue` and
    `@green` missing afterward (recovered with a fresh `bootstrap`).
    `_desktop_cleanup` now gives the container up to 30s to shut down
    gracefully (SIGTERM → nspawn forwards a clean poweroff) before
    escalating to SIGKILL, with an explicit warning if it has to — but
    **any caller (including CI) must budget its own outer timeout
    comfortably above `--timeout` plus that 30s**, or risk the same thing.
- **`qemu --vnc[=port]`** (default port 5700) — serves the real QEMU
  framebuffer over VNC-over-websocket instead of a local GTK window (QEMU's
  own `websocket=` vnc suboption — confirmed live on this host's QEMU
  8.2.2, opens both raw VNC on 5900 and the websocket bridge together, no
  separate `websockify` proxy needed).
- **`watch [--port=N]`** — host-only local dashboard
  (`http://127.0.0.1:8090/` by default): one panel live-tails whichever
  `*-console.log` is newest (from `desktop` or `verify-boot`), the other
  embeds a noVNC viewer for a `qemu --vnc` session. Plain `python3
  http.server` stdlib, nothing leaves `127.0.0.1`. Verified live: served
  real, correct content from an actively-written console log across
  process boundaries via simple byte-offset polling.

## Fully-automated GUI test harness: `gui --click/--type/--key/...`

`cmd_gui` (host-only, boots root.img/esp.img headless via OVMF+QMP+
guest-agent, no display window — see its own header comment) now runs an
**ordered sequence of real UI-driving actions**, not just a single `--exec`
+ final screenshot:

```
test-env/test.sh gui --click=100,200 --type="hello" --key=ret \
    --screenshot=out.ppm --exec="gsettings get org.gnome.desktop.interface gtk-theme"
```

Actions run in the exact order given on the command line (click → type →
key → screenshot → exec, for the example above). Flags: `--exec=`,
`--click=X,Y[:button]`, `--doubleclick=X,Y`, `--move=X,Y`, `--type="text"`,
`--key=COMBO` (`ret`, `tab`, `ctrl+alt+t`, `alt+F4`, ...), `--sleep=SECS`,
`--screenshot=<file.ppm>` (repeatable), plus the existing `--out=`/`--timeout=`.

**Why QMP `input-send-event` instead of xdotool/ydotool:** it injects real
HID events at the guest's emulated USB keyboard/tablet
(`-device usb-kbd -device usb-tablet`, already wired up) — the same path a
physical keyboard/mouse takes. This makes it **display-server-agnostic by
construction**: it works identically whether the guest desktop is running
X11 or Wayland, since the guest OS itself translates the HID reports, not
us. This is *why* it's the right approach here and not the nspawn+X11/
Wayland-socket-forwarding path explored earlier in this investigation: that
path hit a real, confirmed dead end — a headless `gnome-shell --headless`
compositor crashes on any real GL/EGL-touching Wayland client (root-caused
to this host's broken NVIDIA EGL vendor file sorting before mesa's), and
neither `xdotool` (X11-only) nor `ydotool`/`wtype`/`wlrctl` (need
`/dev/uinput`, confirmed absent in the nspawn container, or a running
Wayland compositor) are installed in the shanios image at all — confirmed
live via `pacman -Qi ydotool xdotool wtype` all returning "was not found",
and `pacman` itself isn't even present in a *booted* shanios instance
(immutable image — packages are baked in at build time only, not
installable live). QMP input injection sidesteps this whole class of
problem: nothing new to install anywhere, works the same for every desktop
environment this repo tests (GNOME/Plasma/Cosmic), X11 or Wayland.

Coordinates are real framebuffer pixels, resolved against the **current**
resolution automatically (a screendump is taken to read the PPM header's
width/height) on every `click`/`move` call — correct even if the desktop
resizes between actions, at the cost of one extra screendump round-trip per
click.

**Verified live, this session:**
- `_qmp_click`/`_qmp_key`/`_qmp_type` (the exact functions shipped in
  `test.sh`, sourced and called directly) all executed against a real,
  running QEMU instance with zero QMP protocol errors. `_qmp_click`
  correctly auto-detected a 1280×800 framebuffer and computed exact
  normalized abs coordinates (400,300 → abs(10240,12288), matching
  `x/w*32767` exactly).
- Sending `_qmp_key esc` produced a **visually confirmed, screendump-
  captured change** in the guest's own rendered output (OVMF's PXE fallback
  text changed from `PXE-E16: No valid offer received` to `PXE-E21: Remote
  boot cancelled` after the Esc keypress) — real proof the HID injection
  path reaches and affects real guest firmware/OS, not just that the QMP
  call returns success.

**NOT yet verified: a full real-desktop click/type test (e.g. clicking a
  real GNOME/yad button and confirming the app reacts).** Blocked by two
  separate, pre-existing environment facts, not by anything wrong in the new
  code:
  1. **This host has no `/dev/kvm` at all** (`vmx`/`svm` absent from
    `/proc/cpuinfo` — no hardware virtualization exposed, likely itself a
    VM/container without nested-virt). `cmd_gui`/`cmd_qemu` fall back to
    TCG (pure software emulation), which makes a full GNOME boot
    impractically slow to iterate on here.
  2. **The test-env's current `disk/esp.img` is a genuinely empty FAT32
    volume** — confirmed by loop-mounting it read-only via
    `udisksctl loop-setup -r -f` (no root needed) and finding zero files,
    not even `\EFI\BOOT\BOOTX64.EFI`. This is why `cmd_gui`/`cmd_qemu` hit
    OVMF's PXE fallback instead of booting shanios at all: these disk images
    were only ever taken through `bootstrap` (writes straight to the
    `@blue`/`@green` subvolumes for nspawn testing) and never through a real
    `install`+`configure` pass, which is what actually runs
    `gen-efi.sh`/`finalize_boot_entries` to populate the ESP with a bootable
    UKI. **`cmd_gui`/`cmd_qemu` appear to have never been exercised
    end-to-end in this environment before this session.** To get a real
    bootable image for a full desktop-level UI-automation test: run
    `test-env/test.sh install -p <profile>` then `configure -p <profile>`
    (needs the sibling `os-installer-config` checkout, confirmed present at
    `../os-installer-config`) against a fresh whole-disk image, *not* just
    `bootstrap`.

  **Reconciled with the boot-path change (2026-09-19):** `cmd_qemu`/
  `cmd_gui` no longer boot `disk/esp.img` unconditionally — they resolve
  their backing image through the shared `_resolve_qemu_boot_drives()`
  helper (env `SHANIOS_TEST_QEMU_DISK`, default `auto`), which **prefers
  `disk/install.img`** (the whole-disk image `install`+`configure`/
  `bootstrap` actually produce and populate with a signed UKI) and only
  falls back to the empty `root.img`+`esp.img` pair when `install.img` is
  absent, emitting a warning so the empty-pair case is never silent. The
  empty-pair hazard itself is **not removed** — `disk` still creates both
  images blank and nothing in the supported flow populates them, so
  `SHANIOS_TEST_QEMU_DISK=root` (or an absent `install.img` under `auto`)
  still boots to firmware PXE exactly as documented above; the fix is that
  the default path no longer lands there by accident. `cmd_iso` still uses
  `root.img`+`esp.img` directly as blank install targets (the live
  installer writes its own), bypassing the helper entirely.

## Host-side fix: `run_in_container.sh` now hands build output back to the invoking user

Found while chasing the `esp.img` investigation above: the container
`run_in_container.sh` launches runs as root (`--privileged`, no `--user` —
real `losetup`/`mount`/`nspawn`/`cryptsetup` work inside it needs that), so
everything it writes under the bind-mounted repo root — most importantly
`test-env/disk/*.img` — came back **root-owned on the host** (confirmed
live: a freshly bootstrapped `root.img` was `644 root:root`). That silently
blocks every HOST-ONLY command needing write access to those images
(`qemu`, `gui`, `iso` — deliberately run outside the container, on real
host hardware/display) the instant they're run as a normal user: `gui`
couldn't even open `root.img` for the write-mode boot it needs to perform.
A plain host-side `chown` after the fact can't fix this either — only root
can `chown` to an arbitrary UID, and `run_in_container.sh` itself runs
unprivileged. Fixed by appending a `chown -R $(id -u):$(id -g)
test-env/disk output` to the container's own command string, run from
*inside* the container (where it genuinely is root) right before it exits,
regardless of the user command's own exit code. Verified live: a no-op
`run_in_container.sh /usr/bin/true` invocation flipped `test-env/disk/{root,esp}.img`
from `root:root` back to the real invoking user.

**Correction (2026-09-24): that chown must not reach the slot overlays.**
As first written (`chown -R test-env/disk`) it also recursed into
`test-env/disk/nspawn-overlay-*/upper`, the slots' copied-up system files:
all of them became host-user-owned with setuid stripped (`sudo`,
`dbus-daemon-launch-helper`, a user-owned `/etc/shadow`), and cupsd's
retry loop over its "insecure" notifier wrote a 107 GB log into the slot.
It now skips `nspawn-overlay-*`. See shani-testbed/AGENTS.md for the rest,
including the removal of the never-bootable `root.img`/`esp.img` pair:
`install.img` (GPT: ESP + btrfs) is the only disk now.

## For changes to `install.sh`/`configure.sh` (in the sibling `os-installer-config` repo)

Those scripts are fully driven by `OSI_*` environment variables — no GUI
required. Use `build.sh test install [--encrypted]` and
`build.sh test configure` to actually run them end-to-end against fresh
loop-backed disks and verify the result (LUKS unlockable with the test
passphrase, user account created, etc.) — this is real coverage that used
to not exist at all; don't quietly let it regress back to "a human has to
click through the installer to test this."

## Supply-chain discipline

Every download this pipeline does — the builder image, packages inside
the container, the base image, the ISO, an AMI — should be checksum- and
signature-verified with a **hard failure** on mismatch, matching the
existing ISO path's policy (`scripts/build-iso.sh`). If you add a new
fetch step, make it fail closed by default; a soft-fail "warn and
continue" on a missing/mismatched signature has been a real, shipped bug
here before (the AMI/packer path).

## Boundaries

- ✅ **Always**: run the real test harness (`clean`→`ca`→`bootstrap`→...→
  `clean`) for any build/boot logic change — `bash -n` and a source read
  have both missed real, shipped bugs here before.
- ⚠️ **Ask first**: rotating the MOK key, rewriting git history to scrub
  the leaked MOK key blobs, or regenerating the GPG/SSH signing keys — all
  four are re-verified present as of 2026-09-18 and explicitly documented
  as needing a human architecture decision, not a code patch.
- 🚫 **Never**: enumerate, grep, or read anything under `test-env/disk/` or
  `cache/` — these are build artifacts and loop-mounted images (hundreds
  of thousands of files, partly permission-restricted), not source.

## Audit-verified known issues (confirmed present)

- **The base image no longer carries a machine identity (2026-11-15).**
  `/etc/machine-id` is emptied at the end of the chroot step (systemd treats
  the boot as a first boot and commits a fresh id), and there is no
  `/etc/hostname` (shani-first-boot names the machine). Both were baked in:
  configure.sh replaced the machine-id on install, but a factory reset wipes
  /etc's overlay and fell back to the image's, so every reset machine shared
  one machine-id and the name "shanios". Needs an image build to take effect.

- **The boot-failover hook's candidate guard could not match a correctly-configured
  machine, and its `+3-0` marker is load-bearing — both settled on real firmware
  2026-10-18.** The entry above records this hook as fixed and describes its guard
  as *"only when the current default carries a tries counter"*. Both halves of
  that were wrong in ways that mattered, and neither was visible without booting.

  **The guard was dead code on any correctly-configured machine.** It decided by
  pattern-matching the `default` **string** in `loader.conf` and never looked at
  the filesystem. systemd commit `4301ad0` ("boot: Strip boot counter from entry
  id", fixes #38813, 2025-09-11) made `boot_entry_parse_tries()` *set*
  `entry->id` with the counter **removed** — so on the systemd this image ships
  (v262) `shanios-blue+3-0.conf` has id `shanios-blue.conf`, and `loader.conf`'s
  default is `efi_fnmatch`'d against that id. **The base ID is the spelling that
  matches.** A correctly-written `loader.conf` therefore names the plain id even
  when the entry on disk is marked — precisely the case `case "$CUR" in *+*-*)`
  could not match. It could only fire when `loader.conf` used the one spelling
  systemd-boot does *not* match. The default is now resolved against the entries
  directory instead of re-derived from a string.

  **The `+3-0` suffix is a marker, not decoration.** The sibling
  `os-installer-config` removed it from the active slot on the reasoning that the
  counter is frozen and so is dead weight. The counting is frozen; the conclusion
  does not follow. The suffix is the hook's only trigger, and a first install —
  where there is no deploy and therefore nothing else in the chain — became
  unrecoverable. This repo's own `+3-0` entry cites a comment describing the id
  as the full filename, which is **pre-`4301ad0` behaviour described as current**;
  it is corrected in place at the hook.

  **Three more defects, all found by booting and all of the same shape — a failure
  path with no diagnostic:** the marked-entry lookup was built as
  `$CUR` + `+*-*.conf`, which asks for `shanios-blue.conf+3-0.conf`, a filename
  that cannot exist (the counter goes before the `.conf`); the ESP mount's own
  error was discarded with `2>/dev/null`, leaving *"is the ESP reachable at
  pre-mount?"* open through an entire investigation; and `systemctl enable`'s
  error was discarded the same way, which hid the arming failure for a session.
  Each now reports its own failure.

  **The in-boot recovery unit had never run, for three stacked reasons**, none of
  which was a systemd fault despite two of them reporting like one: the harness
  never installed the unit (see `shani-testbed/AGENTS.md`), the unit carried both
  `WantedBy=emergency.target` and `Conflicts=emergency.target` so the target
  stopped the unit it wanted, and it read its own guard's input from a `@data`
  mount the hook had made and dracut had since torn down.

  Verified on real firmware, from an unbootable default on a first-install ESP:
  three boots to an unattended `shanios login:` on the good slot, both entries
  intact, nothing deleted, marker and `switched_from` cleared. Full record in
  `shani-testbed/powercut/STATE.md`.


- **`promote-stable.sh` verified reachability, not bytes — and the validator
  that does verify them was called by nothing. FIXED 2026-10-16.**

  Every verification `promote-stable.sh` performed was a *fetchability* check:
  `curl --head` (or `rclone lsf`) against the artifact and each sidecar on
  SourceForge and on R2, plus `--expect` matching the tested build. A truncated
  upload, a corrupted mirror, or a substituted artifact whose `.sha256` and
  `.asc` are both perfectly reachable satisfies every one of those, and the
  promotion would then publish it as **stable** — the last step before every
  user who runs `shani-deploy`.

  `scripts/validate-image.sh` is the gate that proves the bytes: it recomputes
  the SHA256, verifies the detached GPG signature against the pinned signing
  key, checks that `latest.txt` names the on-disk artifact, and confirms every
  package the profile declares is present in the resolved manifest of what
  actually shipped. It has existed since 2026-09 and **was invoked by nothing
  anywhere in the workspace** — its only mention anywhere was a *comment* in
  `promote-stable.sh` explaining a filename. A correct verifier that is never
  called is not a gate.

  It is now called, fail-closed, **before** the network checks: verifying local
  bytes is both the cheapest failure and the only one whose cause is
  unambiguous. This is the "Supply-chain discipline" rule above — hard failure
  on mismatch, soft-fail having already shipped a real bug on the AMI path —
  applied to the one path that was missing it.

  **Two details that are load-bearing, not decoration.**

  *The artifact must be present locally to be promoted.* That is a deliberate
  behaviour change: an operator promoting from a machine holding only the
  remote copy must fetch it first. Promoting bytes nobody on this machine has
  verified is exactly the case worth refusing.

  *`validate-image.sh` resolves its target from the **local** `latest.txt`
  (`cache/output/<profile>/<date>/latest.txt`), while the promotion publishes
  the name resolved from the **remote** pointer
  (`cache/output/<profile>/latest.txt`).* Those are two different files, so the
  gate could cheerfully verify one image while promoting another. The
  promotion now cross-checks them and refuses on disagreement. `--only=iso`
  skips the whole block, with a log line, since no base image is being
  promoted.

  **`tests/test-promote-gate.sh`** (14 assertions, 3 negative controls) covers
  the wiring AND the behaviour, by running a **scripted copy** of the promotion
  with the network, the uploads and `validate-image.sh` itself replaced by
  stubs. It never runs the real `promote-stable.sh` — this file's own note is
  blunt that "R2_BUCKET= empty is reset to `shanios` by the script — run it
  from a scratch copy on a machine with no rclone remote, or it really
  promotes."

  **Two of its controls were vacuous on the first run and that is worth
  recording**, because both are the exact shape this repo's other entries warn
  about. The behavioural cases exited at `check_dependencies_upload` and then
  `CURL_RETRIES: unbound` — a hand-written stub `config.sh` missing variables
  the real one defines — so the script died *before* the gate, every case
  "passed" for the wrong reason, and both negative controls were proving
  nothing. Fixed by using the **real** `config/config.sh` sandboxed through
  `cwd` (`OUTPUT_DIR` is `realpath -m ./cache/output`, so a scratch directory
  redirects every path without overriding anything). A third failure was a curl
  stub printing to stdout when the script fetches with `--output` to a *file*.

  **The local-preservation rule also made CI promotion impossible — FIXED
  2026-10-25 (`_ensure_local_artifact`).** The promote workflow runs on a fresh
  runner where `cache/output/<profile>/<date>/` does not exist at all, so the
  rule above ("the artifact must be present locally") was not a gate there but
  a guaranteed failure: the gate died on `validate-image.sh: release dir not
  found` before a byte was ever downloaded (real failure: the gnome promote
  job, 2026-10-23 — R2 held every file at 200; the runner held none). The gate
  now feeds itself first: `_ensure_local_artifact` fetches the image, `.sha256`,
  `.asc`, `.packages.txt` and the dated `latest.txt` from the same R2 folder
  the remote pointer was resolved from, resumably (`--continue-at -`), only
  when something is missing (a complete local copy is judged as-is, never
  re-fetched); `--no-r2` keeps the local-copy-only behaviour, and anything
  still missing after the fetch aborts naming the gaps — curl's exit code is
  deliberately re-checked, since a contentless 0 is the truncated-download
  class. Verified three ways: the suite (`test-promote-gate.sh`, 25
  assertions) gained a fetch section whose every case can go red (removing
  the fetch call fails 6 of them), and the real R2 folder that failed
  promotion named (`/gnome/20261023/`) HEADs 200 for all five files the gate
  reads.

- **A power cut mid-update leaves the default pointing at a candidate that
  cannot mount, and nothing moves it back — FIXED 2026-10-16.** Found from a
  real machine: dracut emergency mode, `Failed to mount /sysroot` three times
  four minutes apart, then an emergency shell; the operator recovered by
  running `shani-deploy` from the still-good partition.

  **The chain had a gap that only a power cut could reach.** `boot_hard_failure`
  is written by the dracut `pre-mount` hook *before* the root mount, so a
  candidate that cannot mount still leaves evidence — and `shani-auto-rollback`
  acts on that evidence, but from a **systemd timer inside a boot that
  succeeds**. The failing boot cannot act on its own marker, and the default
  still points at the candidate that just failed. So the machine only recovers
  if someone knows to pick the other slot at the menu.

  **The `+3-0` tries entry that was supposed to cover this does not work on
  this systemd.** `finalize_boot_entries()` gives the unproven candidate
  `shanios-<slot>+3-0.conf` and documents that systemd-boot "automatically
  falls back to the fallback entry if it fails to reach multi-user.target".
  This repo already recorded (a real qemu+OVMF boot) that **systemd-boot does
  not decrement the tries counter on systemd 261** — upstream #40405. Three
  identical failures four minutes apart is what that looks like. The comment
  describes behaviour the shipped systemd does not have.

  **The fix acts where the failing boot still has a say.** The same `pre-mount`
  hook now checks, *before* overwriting the marker, whether a `boot_hard_failure`
  from an earlier boot exists. If it does, it mounts the ESP (`blkid -L
  shani_boot`) and rewrites the single `default` line in `loader.conf` to the
  first entry that is not tries-counted. The next boot lands on the known-good
  slot with no menu navigation and no operator knowledge required — which is
  the whole point of blue-green.

  **Deliberately narrow, and it fails open.** Any doubt changes nothing: it acts
  only on a pre-existing failure marker, only when the current default carries a
  tries counter (exactly how a deploy marks an unproven candidate), and only by
  rewriting `default`. **No boot entry is ever deleted.** It is also
  self-limiting — after the switch the default is a plain entry, which does not
  match, so it cannot ping-pong between two broken slots.

  `tests/test-boot-failover.sh` (10 assertions, 4 negative controls) lifts the
  decision verbatim and drives it. **One of its four controls was vacuous on the
  first run and mutation is the only reason that is known**: "already a plain
  default -> unchanged" was satisfied by the `FALLBACK != CUR` clause rather
  than by the tries-only restriction, so a mutant that dropped the restriction
  still scored 10/10. The case now lists a *different* plain entry first, which
  is the only arrangement where the restriction decides the answer; that
  mutant fails 1, and a mutant that lets a tries-counted entry serve as the
  fallback fails 2.

  **The rewrite is not sufficient on a real machine, and the test that proved it
  could not have caught that — FIXED (2026-10-17), and this is the most important
  thing in this entry.**

  `finalize_boot_entries()` (`shani-deploy.sh:2092`) runs
  `bootctl set-default "${loader_default}"` after every deploy, which persists
  the EFI variable **`LoaderEntryDefault` naming the candidate**. And
  `config_select_default_entry()` in v262 `src/boot/boot.c` tries, returning on
  the first match: `LoaderEntrySysFail`, `LoaderEntryOneShot`,
  `LoaderEntryPreferred`, the saved entry, **`LoaderEntryDefault`** — and only
  then `default` in loader.conf. **loader.conf is seventh of eight.**

  So on a real machine the hook rewrites the file, the variable still names the
  candidate, the variable wins, and the machine boots the candidate that just
  failed — on every subsequent boot. The hook now clears all four variables
  (an efivarfs node is deleted by writing zero bytes to it; no `efibootmgr`
  needed), reports which it cleared, and says so loudly if one cannot be
  cleared rather than continuing as if it had.

  **How it survived a green end-to-end test is the reusable part.** The field
  test booted a genuinely unbootable candidate for real and watched the next
  boot land on the good slot — and the testbed's EFI variables were **unset**,
  because no real deploy had ever run there. The precondition that made the
  test pass is precisely the one a deploy actively violates. A passing test
  whose precondition the production path guarantees to be false is not a
  passing test.

  The `SHANIOS_EFIVARS_DIR` override exists so the suite can drive this against
  a scratch directory. **It must never point at the real efivarfs:** the code
  deletes four persistent variables, and this host boots GRUB (so it has
  `LoaderDevicePartUUID`/`LoaderInfo` and none of the four) — an accidental run
  against a live efivarfs would be *silent* on a GRUB box and destructive on a
  systemd-boot one. Only the four systemd-boot names are touched, which is what
  makes that asymmetry possible.

  **The sweep: exactly one production writer, and it is covered.** Every
  `bootctl set-default` and every `default ` write to `loader.conf` across
  shani-deploy, shani-install-media, shani-settings, shani-pkgbuilds and
  os-installer-config:

  | where | what it writes | correct? |
  |---|---|---|
  | `shani-deploy.sh:2092` | `bootctl set-default "${loader_default}"`, variable = `shanios-<slot>.conf` | yes - the base ID |
  | `shani-deploy.sh:2079,2083` | `default ${loader_default}` in loader.conf | yes |
  | `os-installer-config/scripts/configure.sh` | `default ${OS_NAME}-${slot}.conf` | yes - but its COMMENT said "use a glob pattern", which is the one thing that does not work. Fixed there. |
  | the dracut failover hook | loader.conf **and now the EFI variables** | yes |

  `configure.sh` deliberately omits `bootctl set-default` (unreliable efivarfs
  in a chroot), so **a freshly installed machine has no `LoaderEntryDefault` and
  a deployed one does.** That asymmetry is exactly why the field test could not
  see the override: the testbed had never run a deploy.

  **A hazard worth knowing about, observed rather than derived.** If BOTH
  `shanios-blue.conf` and `shanios-blue+3-0.conf` exist on the ESP - which
  accumulated scenario state in the testbed did, and which `finalize_boot_entries`
  can also leave - both entries have the **same ID**, `shanios-blue.conf`,
  because the tries suffix is stripped for ID purposes. `config_find_entry`
  returns the first match in `config->entries` order, so which one
  `default shanios-blue.conf` resolves to depends on systemd-boot's ordering
  rather than on anything readable from the ESP. Both load the same UKI in a
  normal post-flip state, so it is harmless there - but it does mean that line's
  effect is not self-evidently checkable by reading the ESP.

  **What is still unverified:** the end-to-end test with `bootctl set-default`
  actually run first. The variable-clearing path itself is no longer in that
  category — it was measured on real efivarfs and was **broken**. Below.

- **The variable-clearing wrote to the node instead of removing it, so it
  cleared nothing — FIXED 2026-10-17. It shipped broken.** The clearing was
  `printf '' > "$_efivarfs"/${_v}-*`, on the belief — stated in the hook's own
  comment and in the test — that "an efivarfs node is deleted by writing zero
  bytes to it". Measured on real efivarfs in a real firmware boot (edk2-ovmf,
  installed image, `iso-install --boot-only --console-exec`; the measurement is
  `shani-testbed/boot-probes/efivar-proof.sh`):

  | operation | rc | the node afterwards |
  |---|---|---|
  | `printf '' > $node` | 0 | **still there, size UNCHANGED (180 bytes)** |
  | `truncate -s 0 $node` | 0 | still there |
  | `rm -f $node` | 0 | **gone** |

  Both zero-byte forms are **silent no-ops**: exit 0, no output, nothing
  changed. So on every machine the hook logged *"cleared EFI variables that
  outrank loader.conf"* and cleared none — and `LoaderEntryDefault`, which
  `finalize_boot_entries` persists on every deploy via `bootctl set-default`,
  kept naming the candidate that had just failed, still beating the
  `loader.conf` line the hook had rewritten correctly. **The one half of the
  fix that reaches a deployed machine did nothing, and reported that it had.**

  The hook now unlinks and then **verifies the node is gone**, because `rc=0` is
  exactly what the broken version believed and it meant nothing.

  **The premise was never true; it was written down as fact.** The comment said
  an efivarfs node *is deleted* by a zero-byte write. That is the
  widely-repeated idiom and it is wrong here: an ordinary file truncates,
  efivarfs ignores it, only `unlink` deletes.

  **It was green because its own test accepted the wrong state.**
  `tests/test-boot-failover.sh` treated an *empty* node as proof of deletion,
  on the stated ground that a zero-byte write deletes on real efivarfs and only
  truncates on an ordinary file, so "tmpfs cannot reproduce that kernel
  behaviour" and only the *issuing* of the write was assertable. It can: `rm -f`
  is a real unlink on both, so the test now asserts the node is **gone**, which
  also separates *deleted* from *truncated* — the two states the old assertion
  treated as one. 21 assertions, 4 mutations confirmed red (zero-byte write
  restored 16/21, `truncate` 16/21, exit status trusted again 17/21, only two of
  the four names cleared 18/21).

  **Worth carrying forward.** *"The write is issued, not its effect"* is a
  legitimate concession only when the effect is unreproducible **in principle**.
  Here it was reproducible in principle and merely unobserved, and the
  accommodation is precisely what let a no-op pass as a working fix. When a
  test's tolerance is justified by "the real thing can't be simulated here",
  the first question is whether the tolerance is instead covering a bug — and a
  check that accepts a degraded state of its own subject is a check reporting on
  itself, not on the code.

  **Still unverified (from the entry above):** a real UEFI boot of the failure
  itself (no `/dev/kvm` here), and the case where the default had NOT yet
  flipped — a power cut during the extract leaves the old slot as default and the
  machine simply boots, which needs no fix but leaves an incomplete candidate
  sitting on disk for the next deploy to repair.

  - **`vmspawn` silently discards everything the guest wrote, so it cannot answer
  "did this boot change the disk?" — FIXED with an opt-in `--commit`
  (2026-10-17). Read this before testing any boot-time behaviour that is
  supposed to persist.**

  `lib/vmspawn.sh` boots a qcow2 overlay backed by `install.img` and throws the
  overlay away on exit. Correct default — a boot should not scribble on the image
  — but it makes an entire class of question unanswerable **by omission rather
  than by design**: a hook that rewrites `loader.conf`, a service that clears a
  marker, a deploy that flips a slot. Those tests do not fail. They read the
  pre-boot state, which is byte-identical to what a boot that did nothing would
  leave behind.

  **What it cost, because the symptom reads exactly like a product bug.** The
  dracut boot-failover hook above was investigated across a long stretch on the
  conclusion that its write to `loader.conf` was being lost. Three independent
  guest writes came back missing from disk: a cleared `boot_hard_failure` marker
  still present, an ESP file the guest created absent, and the rewritten
  `loader.conf` unchanged. For several steps the conclusion was "the hook is
  losing its write". **The hook was fine.** Two escapes eventually narrowed it:
  a guest that *deletes* a file and reboots still found the file, and a marker
  the hook had explicitly cleared came back on the next boot. Neither is a
  shape a real boot produces.

  **Asymmetry worth remembering:** the same ESP, written from a `systemd-nspawn`
  session, *did* persist (read back from the host after `clean`). Writes reach
  `install.img` through the harness's loop device; only the `vmspawn` path threw
  them away. So `nspawn` write tests and `vmspawn` write tests disagreeing is a
  known tell, not a mystery.

  Use `test vmspawn --commit` for any assertion that a boot *changed* something.
  It is opt-in because it mutates the image; every run logs which way it went
  (`committed the guest's writes…` vs `guest writes discarded…`). It has a
  control suite (`shani-testbed/tests/vmspawn-args.sh`, four mutations confirmed
  to go red) because a flag that parses but does nothing is the exact shape of the
  bug it fixes.

- **The builder image had no qemu, no OVMF and no swtpm, so the firmware-boot
  commands were unreachable rather than broken — FIXED (2026-10-17), in
  `shani-builder/docker/Dockerfile`.**

  `qemu-system-x86_64`, `qemu-img`, `edk2-ovmf` and `swtpm` were all absent from
  `shrinivasvkumbhar/shani-builder:latest`, which took three different shapes and
  none of them loud:

  - `iso-install` **worked**, because it runs `pacman -Sy` for the missing tools
    on every invocation (`lib/isoinstall.sh:_isovm_tools`). The builder container
    is `--rm`, so the install is discarded each time — every run re-downloads and
    re-installs, and a run with no network fails at the very end of a boot that
    takes minutes. Its comment says "pacman cache is persistent", which is true of
    the bind-mounted cache and false of the installation.
  - `qemu` and `gui` have no preflight at all. `lib/qemu.sh` exits 1 and prints
    `apt install qemu-system-x86 ovmf   (Debian/Ubuntu)` — Debian instructions,
    on an Arch image, for a command that cannot work.
  - So a real capability looked present — the commands exist, the README
    describes them, `iso-install` is even documented with real transcripts — while
    being unreachable, with the only evidence a missing binary.

  This matters here specifically because `iso-install --boot-only
  --console-exec=...` is **the only way to run a command against the image's own
  kernel** (nspawn shares the host's), which is what the power-cut work above
  needs. `qemu-base` depends on `qemu-img`, so the one package covers both the
  firmware boot and `vmspawn --commit`'s overlay commit.

- **The dracut boot-failover hook only reaches machines on an image build, and
  it is the base-image cache guard that guarantees that. Verified, not assumed
  (2026-10-16).**

  `99shanios/shanios-boot-failure-hook.sh` lives in the initramfs, so editing it
  changes nothing about an already-built image — the slot in the testbed carries
  an initramfs dated 2026-09-22, and a hook edit does not regenerate it. That
  looks like the fix cannot ship, and it nearly was recorded that way here.

  **It ships, and the mechanism is already in place.** `build-base-image.sh`'s
  cache key hashes both `shared/overlay/rootfs` and `<profile>/overlay/rootfs`
  with a fixed-metadata tar, so any change under the overlay changes the key and
  forces a rebuild. The comment above that code cites the precedent outright: the
  **2026-10-08 dracut.conf change that made USB-SSD installs boot** is an
  overlay-only fix that was skipped by the cache and exited 0. Same class, same
  guard, already fixed once.

  So the correct reading of a hook change is: **correct code, ships on the next
  image build, and the cache will not let that build be skipped.** What it is
  NOT is testable against the existing `install.img` — which is why the
  power-cut scenarios in `shani-testbed` have to inject the hook and regenerate
  the initramfs first, rather than simply booting what is there.

  **Measured alongside this:** the module is definitely present and running in a
  booted slot. `lsinitramfs` reported **zero** `99shanios` entries, which reads
  as "the module was never included" and is wrong — `/etc` is mounted as
  `overlay`, and `shanios-overlay-etc.sh` is the only thing in the system that
  mounts it. **`lsinitramfs` on dracut 111 did not surface those paths**, so a
  grep over its output is not a reliable way to ask whether a custom dracut
  module made it into an initramfs. Ask something that can only be true if the
  hook ran.

- **`99shanios/module-setup.sh` did not install the binaries its own hooks call —
  FIXED 2026-10-17.** `inst_multiple` listed `blkid mount umount mountpoint
  mkdir rmdir rm printf sed`. The hooks also run **`cat`, `cp`, `ls`,
  `readlink`, `tr`, `head`, `basename`**, and two of those are load-bearing for
  the boot failover itself: `cat` reads the previous `boot_hard_failure` back
  into `PRIOR_FAILURE`, and `cp` is what backs up and rewrites `loader.conf`.

  **A binary missing from that list is not a build error and not a boot error.**
  The hook runs, the shell reports nothing useful, and the logic silently does
  nothing. That matches the console exactly and is why the mechanism looked
  inert: six boots logged `boot_hard_failure written` — **`printf` is
  installed** — with no DIAG line (`ls`/`readlink`/`tr`) and no default rewrite
  (`cp`). From a console that is indistinguishable from a hook that never ran,
  which is exactly how it was read for an entire session.

  The DIAG lines are what made the gap findable at all. They were added for the
  opposite reason — a branch that runs and succeeds is indistinguishable from
  one that never ran — and they are shell functions' output built from command
  substitutions over binaries that were never installed, so the instrumentation
  designed to expose this was itself disabled by it.

  **How it was found, and the limit of that finding:** by extracting every
  external command the three hook scripts reference and diffing them against
  `inst_multiple` — not by reading the hook. Attempting to reproduce it in an
  ad-hoc `dracut` install (the builder image ships **no dracut and no kernel**
  at all, and `dracut --list-modules` would not see the module even with it
  installed) could not confirm the binaries were actually *absent* from a real
  initramfs. So this is fixed on its own terms rather than as a proven root
  cause: **a hook that shells out must declare what it shells out to**, and the
  declared list is the only thing that makes the dependency reviewable.

  **Two false passes on the way, both the shape this file keeps recording.**
  `dracut` produced no initramfs at all in those containers, and the check
  printed `NO` for every binary in both the "before" and "after" runs — an
  all-red result that was pure absence, and would have been reported as
  "confirmed absent" by anyone not looking at whether the file existed.

- **Nothing validated that an ISO embeds the layers it should carry — FIXED
  (2026-10-06, `fe4243a`).** Two real failures on the same day both passed
  every existing check while shipping an ISO with **no snap layer**:
  `build-snap-image.sh` looked up its list at a path no profile uses and
  `exit 0`'d, and plasma's flatpak layer could not be built at all (over a 15 GiB
  budget). `build-iso.sh` logs a missing layer at **INFO** ("No snapfs.zst ...
  skipping"), so nothing downstream ever noticed — a missing *optional* layer is
  tolerated by every stage including the logs. New `scripts/check-iso-layers.sh`
  loop-mounts the built ISO and asserts fail-closed: (1) every `*.zst` in the
  release dir is embedded at the same byte size (base image mapped to
  `rootfs.zst`, the name `build-iso.sh` gives it), and (2) a profile that
  *defines* a layer (its own or shared package list) must have that layer
  present — defined-but-absent is a failure, not a skip. `build-iso.sh` runs it
  right after `mkarchiso`. Verified live both directions: plasma 20261006 and
  gnome 20261006 both PASS; hiding `flatpakfs.zst` from the release dir makes it
  exit 1 (then restored byte-identical), so the check can actually fail.
  **Transferable lesson:** when a builder tolerates a missing input, the
  *artifact* it produces needs its own assertion — "the log said skipping" is not
  evidence the artifact is complete.

- **ISO size: compression is already near-optimal; the only real lever is
  content, which is high-risk here (measured 2026-10-06).** The gnome ISO is
  6.66 GB: `rootfs.zst` 2.64G, `airootfs.sfs` 1.40G (3.2G uncompressed),
  `flatpakfs.zst` 1.40G, `snapfs.zst` 536M, initramfs 243M. Measured directly:
  `airootfs.sfs` uses `zstd -22 -b 1M` and **reproduces byte-exactly**
  (1424519168 B) on rebuild, so the recipe is deterministic and near the
  time-budget optimum. `xz -Xbcj x86` and `zstd -Xdict-size 1M` both **failed to
  finish** in a 15-minute window on 3.2 GB — xz is too slow to be practical, and
  the ratio gain is unproven. The remaining lever is *content*: `linux-firmware`
  (549M uncompressed), kernel modules (192M), `nvidia-open` (~450M of
  `libnvidia-*`), `libLLVM` (165M). Trimming any of these risks breaking the
  installer boot, and this host has no `/dev/kvm`, so a real boot test is the
  only way to confirm — not done, so **no content was removed**. If size matters
  more than boot-risk, the candidates in descending value are: drop
  `nvidia-open` from the *installer* airootfs (mesa/llvmpipe is present and
  drives the framebuffer), then trim `linux-firmware` to boot-relevant NICs in
  the initramfs.

- **All six profile package lists resolve cleanly against the live repos —
  VERIFIED (2026-10-06), closing the last standing verification gap.** The
  `server` profile had never been resolved at all: CI only builds gnome/plasma,
  there is no server image in `cache/output/`, and the only server check in
  history was a one-off for the two packages removed in 2026-09-23. Resolved
  every profile against its own `pacman.conf` in the builder container:
  gnome 1066, plasma 1185, cosmic 1007, kiosk 578, server 336, gamescope 732 —
  **0 unresolvable in all six.**
  **Two ways to run this that both silently lie, both hit while producing
  this result — worth knowing before trusting any "profile resolves" claim:**
  **(a)** `pacman --dbpath <tmp> -Sp` reports *every* package as
  `target not found`, `base` included. `SyncDbs` defaults to `$DBPath/sync`, so
  the override leaves it pointing at an empty directory (measured: 0 sync dbs
  under the override vs 3 in the image). The resolve is read-only, so just omit
  `--dbpath`. This is the invocation this file previously recorded as the
  verification method; it is corrected in place below.
  **(b)** Omitting `pacman -Sy` first reports `target not found: shani-core` on
  all five desktop profiles, because the builder image's sync dbs predate
  anything published since it was built — the same trap
  `scripts/check-pacman-cache.sh` handles internally.

- **`run_in_container.sh` forwarded only an explicit list of variables, so four
  environment variables the build scripts read were silently ignored -
  FIXED (2026-10-06, `ee6285d` + `e17b8d3`).** Found by auditing every
  `${VAR:-}` read by `build.sh` / `scripts/*.sh` against the forwarding list,
  after `FLATPAK_IMG_SIZE_GIB` turned out to be documented but dead. Three more
  in that class, of two different severities:
  **`CUSTOM_MIRROR_BASE_URL` / `CUSTOM_GPG_KEY_ID`** — the OEM/private-mirror
  injection in `build-base-image.sh` (rewrites the image's `shani-deploy`
  `R2_BASE_URL` and `GPG_KEY_ID` constants). These are **env-only**: there is no
  `getopts` flag for them anywhere, so with no forwarding the feature was
  completely unreachable through `run_in_container.sh`.
  **`BRANCH` / `SHANIOS_CHANNEL`** — `build-base-image.sh` resolves
  `BRANCH="${BRANCH:-${SHANIOS_CHANNEL:-stable}}"`, so `BRANCH=unstable` on the
  host arrived as unset and the build silently produced a **stable** image.
  This one is worse than a dead knob: the artifact is correctly signed and looks
  entirely fine, and `BRANCH` also feeds `compute_variant_name()`, so the wrong
  per-channel cache entry gets written. The `-b` flag *does* work (args are
  passed through), which is what made this easy to miss — the flag path and the
  env path disagreed and only one of them did anything.
  All four default to empty when unset and the scripts use `:-` defaults, so
  unset behaviour is unchanged.
  **Worth reusing as a habit:** when adding a knob to a build script, confirm it
  survives `run_in_container.sh`. A variable set in the host shell but not in
  that forwarding list is not "ignored" in any visible way — the build proceeds
  and produces a plausible wrong result. The cheapest check is the one that
  caught these: `VAR=x ./run_in_container.sh /bin/bash -c 'echo $VAR'`.

- **The snap layer was skipped in TWO places, and fixing only one would have
  left CI broken - FIXED (2026-10-06, `266adca` + `cff2a17`).** Same root cause
  twice, and the order matters if you are reading this to work on it:
  **(1)** `build-snap-image.sh` looked for
  `image_profiles/<profile>/snap-packages.txt`, which no profile has - the list
  is at `image_profiles/shared/snap-packages.txt`. It printed `No Snap package
  list ... Exiting...` and `exit 0`. **(2)** `build.sh`'s `full` **and
  `iso-release` branches each gate on the same profile-local path before
  calling the builder at all**, so the script in (1) was never invoked. Fixing
  only the script leaves both compound commands still skipping the build.
  Checked across all six profiles: the old gate resolves `SKIP` for every one,
  the new gate `BUILD` for every one.
  **Why it stayed invisible:** `build-iso.sh` genuinely treats the layer as
  optional and logs `No snapfs.zst for profile '<p>' - skipping.` at INFO, and
  the old gate logged `No snap-packages.txt ... skipping Snap build.` also at
  INFO. Every log line said "skipping", which reads as a decision rather than
  as a file being looked for in the wrong directory, and a no-op exits 0 so CI
  stayed green.
  **This is the part to carry forward:** when a builder script tolerates a
  missing input, check whether its *caller* also gates on that input - the two
  gates can disagree, and fixing the inner one then looks like a complete fix
  while the outer one still never calls it. `iso-release` is the task
  `build-image.yml` runs on ISO weeks, specifically to wrap the gated stable
  image in these layers, so the release ISO shipped without a snap layer too.

- **`build.sh flatpak -p plasma` could not build its layer at all: 13,847 MiB
  of data into a 13,824 MiB budget - FIXED (2026-10-06).** The size pre-flight
  in `build-flatpak-image.sh` aborted plasma's Flatpak image with
  `Flatpak data (13847 MiB) exceeds 90% of the 15 GiB image budget
  (13824 MiB)` — over by **23 MiB**. gnome (41 apps) fitted; plasma's 45 did
  not, so the layer was buildable for one profile and not the other, with
  nothing in the pipeline reporting that asymmetry. Raised 15 -> 20 GiB rather
  than trimming a curated app list for 23 MiB: the image is a sparse Btrfs
  subvolume, so headroom costs nothing on disk and does not inflate the
  artifact (gnome's `flatpakfs.zst` is 1.5 GB out of a 15 GiB image).
  Overridable via `FLATPAK_IMG_SIZE_GIB`.
  **The size was also spelled twice and could drift** — the byte computation at
  the pre-flight and a literal `"15G"` passed to `setup_btrfs_image` 30 lines
  later — so both now derive from one `FLATPAK_IMG_SIZE_GIB` constant. That
  second half is what would have made the fix silently not apply to the image
  actually created.
  Diagnosed rather than assumed: first confirmed there were **no leaked apps**
  from another profile (40 installed vs plasma's 45; the 5 differences are
  runtimes/extensions, which `flatpak list --app` does not show) and that
  `flatpak uninstall` had in fact succeeded for apps **despite** the
  `dbus-launch --autolaunch ... exited with code 1` errors in the log — so the
  overrun was genuine data, not residue. `build.sh iso` logs
  `No flatpakfs.zst for profile '<p>' - skipping.` as INFO, which is what made
  both this and the snap no-op below invisible at the point of use.

- **`build.sh snap` was a silent no-op for EVERY profile — FIXED
  (2026-10-06).** `build-snap-image.sh` looked for
  `image_profiles/<profile>/snap-packages.txt`. **No profile has one** — the
  list lives at `image_profiles/shared/snap-packages.txt`, and nothing in the
  repo referenced that path. So the script printed `No Snap package list at
  ... Exiting...` and `exit 0`. Because a no-op is a success: CI stayed green,
  `build.sh full` and `iso-release` reported a completed pipeline, and **every
  ISO shipped with no snap layer, on every profile**. The snap layer only
  looked optional because `build-iso.sh` genuinely treats it as optional
  (`No snapfs.zst for profile '<p>' — skipping`), which is what made the
  absence invisible at the point of use. Now falls back to the shared list
  (a per-profile list still wins, so a profile can diverge), and the genuinely
  empty case warns instead of logging an informational "Exiting..." that read
  like a finished build. Verified live: before, `snap -p gnome` printed
  "No Snap package list ... Exiting..." and produced no file; after, it uses
  the shared list and reports **"Contains: 7 snaps with assertions"**,
  producing a 536 MB `snapfs.zst` with sha256 `OK` and a Good GPG signature.
  **The transferable lesson, and the reason this was findable at all:** a
  layer that consumers treat as optional must never be *produced* by a path
  that no-ops successfully. Check that every "optional" input is actually
  present before trusting an ISO/artifact that a log calls complete.

- **The base-image cache guard hashed only the package lists - FIXED
  (2026-10-06).** `build-base-image.sh` decided "the base is unchanged, skip the
  rebuild" by hashing the three `Packages-*` text files and nothing else, so it
  was structurally blind to every other input that determines the base. Two real
  consequences, both hit in one session:
  **(a) a rebuilt builder image was invisible to it.** `:latest` is re-pulled on
  every run, so the base is assembled by whatever the tag resolved to while the
  guard still reported "unchanged" and skipped - leaving a base built by an
  older builder in place and reporting success. Verified live: gnome skipped
  with "Package list unchanged" immediately after a brand-new builder image was
  published. **(b) a package that vanished from a repo was invisible to it** -
  the lists still name it and the cached base "matches", but a fresh build could
  not have succeeded. That is exactly how `shani-core` went missing from the
  pacman db while every profile's `Packages-Base` still listed it (`target not
  found: shani-core` killed both image builds): the guard matched, and skipped a
  build that would have failed. The key now also covers the profile's
  `pacman.conf` and the builder image's **resolved image ID** (not the tag -
  the tag is mutable and re-pulled every run, so hashing it would defeat the
  cache on a no-op pull); `run_in_container.sh` resolves that ID and passes it
  as `-e BUILDER_IMAGE_ID`. The skip log now states what the guard still
  cannot detect (upstream versions moving, a package disappearing) rather than
  implying coverage it lacks. Verified by before/after on the real repo, with a
  negative control (identical inputs still hash equal; the old formula provably
  returns one value for two different builder image IDs - the bug reproduced).

- **A silently corrupted package in the shared pacman cache killed a 40-minute
  image build - FIXED (2026-10-06).** `plasma6-applets-window-title-0.9.0-2-any`
  and `plasma-setup-git-0.1.0-2-x86_64` were truncated inside their zstd frame,
  and plasma's `pacstrap` aborted at the very end with `failed to commit
  transaction (invalid or corrupted package)` after downloading and unpacking
  1475 packages. **The important part is what did not catch them:** `zstd -t`
  **PASSES** (the frame is well-formed) and `tar -tf` **PASSES** (the stream
  lists cleanly). The truncation was inside a valid frame whose payload is
  short, so every decompress-based check - the one you reach for first - calls
  those files fine; only comparing bytes against the repo's `%SHA256SUM%` sees
  it. `scripts/check-pacman-cache.sh` does that comparison for the exact
  versions `pacstrap` would install, and `build-base-image.sh` runs it *before*
  the install so this costs seconds instead of 40 minutes. It is advisory, not
  fatal: the cache is shared with `shani-pkgbuilds`, so deleting from it is not
  this script's call. Two things it learned the hard way, both load-bearing:
  expected hashes must come from the sync databases' `%SHA256SUM%` fields and
  **not** `pacman -Si`, because **pacman 7 prints no checksum field at all**
  (`Validated By : SHA-256 Sum  Signature` and no hash) - a checker built on it
  compares nothing and reports success forever, the same shape as a check that
  cannot fail, which is what the first version did. And it must `pacman -Sy`
  first: verified live, against the builder image's stale db it reported "1
  requested package is in NO configured repo" for `shani-core`, which is
  published and installed - a stale db yields false alarms, and in the mirrored
  case a false all-clear. Indexing extracts each sync db once rather than
  running one `bsdtar` per package (~1500 spawns, >15 min, slow enough to have
  been killed mid-check); it now takes ~2s.

- **Package-shipped `/var` directories did not exist at runtime - FIXED in the
  build, pending the next image (2026-10-01).** `/var` is an empty tmpfs on
  every boot (`systemd.volatile=state`) and the persistent `/data/varlib/<svc>`
  bind sources and `@libvirt`/`@snapd`/... subvolumes start empty, so a
  directory a package ships under `/var` only exists if a tmpfiles.d line
  creates it - and most Arch packages ship none. On a fresh install (real
  UEFI boot of the published 20260925 image): `smb`, `nmb`, `winbind`
  (no `/var/lib/samba/private`), `rpc-statd` (no `/var/lib/nfs/statd`),
  `libvirtd` (via `virt-secret-init-encryption`) and **`apparmor.service`**
  (the snap-confine profile includes `/var/lib/snapd/apparmor/snap-confine`,
  so *no* profile loaded) all failed. `scripts/gen-var-tmpfiles.sh`, run by
  `build-base-image.sh` after overlays + customizations, writes
  `/usr/lib/tmpfiles.d/shanios-package-var.conf` from pacman's own per-package
  mtree (the package's mode and owner; `:` prefixes so existing persistent
  state is never re-chmodded; paths any other tmpfiles.d file declares are
  skipped). Verified: in an Arch container against samba/nfs-utils/libvirt
  (modes match the packages, `:` leaves an existing dir alone, no duplicate
  warnings), and on a real UEFI boot of 20260925 with the generated file
  applied (132 entries) - all six services active. Found by shani-testbed's
  `config-validators`/`service-start` slot-tests; real-boot fidelity needs
  `slot-test --volatile` or `iso-install --boot-only --console-exec`. Until an
  image built with this ships, installed machines still have the failures.

**For the full narrative, verification methodology, and before/after
evidence behind every line below, see `AUDIT-HISTORY.md`.** This section
is deliberately just the current-state summary.

- **Install hooks that shell out to `grep`/`awk`/`vercmp` fail during the
  single-transaction `pacstrap`, and it is harmless — confirmed present,
  benign (2026-09-27).** `build-base-image.sh:202` installs
  `Packages-Base` + `Packages-Desktop` + `Packages-Extras` in ONE
  `pacstrap` call, and alpm runs each package's `.INSTALL` immediately
  after unpacking that package. A hook that calls a tool from a package not
  yet unpacked finds nothing on the target's disk. Reproduced against a real
  `pacstrap -p gnome` with the full package list: 10 failures, and
  `pacstrap` still exits 0. Mapped to the owning hook, all ten:

  | package | hook | missing |
  |---|---|---|
  | systemd | `.INSTALL:22` | `grep` |
  | fontconfig | `.INSTALL:2` | `vercmp` (ships with pacman) |
  | fish | `.INSTALL:2,3` | `grep` |
  | zsh | `.INSTALL:4,5` | `grep` |
  | shani-settings | `plymouth-set-default-theme:299` | `grep` |
  | shani-settings | `.INSTALL:10,12` | `grep` |
  | shani-settings | `.INSTALL:16` | `awk` |

  **They are non-fatal and silently degrading, not aborting.** For
  `shani-settings` all three lines still ran — `.INSTALL` does not run under
  `errexit` — so the log shows three separate errors rather than one abort,
  and the script continues to its next statement. Reading the actual lines:

  - `systemd:22` is `grep -qe '^/usr/bin/systemd-home-fallback-shell$' etc/shells`
    guarding an append, so the consequence is that `/etc/shells` ends up
    without `systemd-home-fallback-shell`. That entry only matters to
    `systemd-homed`, which Shanios does not use.
  - `fontconfig:2` is a `vercmp` version comparison for the font cache;
    nothing is lost, because that is not what populates the cache.
  - `shani-settings.install:10,12,16` read `UID_MIN`/`UID_MAX` out of
    `/etc/login.defs` with `grep` and filter `/etc/passwd` with `awk`, to
    feed the `usermod -a -G sambashare` loop. With both empty the user list
    is never computed, so **no account is added to `sambashare` during the
    initial install**. Harmless *at first install specifically*, because a
    fresh image has no regular accounts yet — users are created later by
    `os-installer-config/configure.sh` — and on any real upgrade `grep` and
    `awk` are long since on disk, so the hook does its job. The case that
    would genuinely matter is re-running that hook on a populated system
    from a root that really lacks `grep`/`awk`, which is not how this image
    is built.

  **Re-confirmed on a full rebuild (2026-10-17), and one of the ten is two
messages rather than two faults.** A fresh gnome base build produced exactly these
10 `.INSTALL` error lines and no others — `grep` not found ×7 (systemd ×1, fish ×2,
zsh ×2, shani-settings ×2), `awk` ×1 (shani-settings), `vercmp` ×1 (fontconfig) —
which is the table above, exactly. Worth knowing because the fontconfig one also
emits a second line that reads like a new and stranger fault:

    /tmp/alpm_XXXX/.INSTALL: line 2: vercmp: command not found
    /tmp/alpm_XXXX/.INSTALL: line 2: ((: < 0 : arithmetic syntax error: operand expected

That is one cause, not two. `vercmp` is missing, the version comparison it was
feeding comes back empty, and the `(( < 0 ))` that consumes it then fails
arithmetically. Anyone counting faults from this log will over-count by one unless
they know the two lines are the same missing tool. Consequence is unchanged and
still bounded to the font cache's version comparison.

**Do not "fix" this by patching the individual hooks.** The real shape of
  the problem is that one transaction cannot guarantee hook ordering. If it
  ever does matter, the fix is to split the install so the packages
  providing hook tools land first — not to edit five `.install` files.
  Fixing `shani-settings.install` alone would also be wrong: it would mask
  the same class for the next package that needs a tool later in the list.

  **Verification note for anyone repeating this.** The target directory
  must be on an **exec-capable** mount. A first attempt into `/tmp`
  produced 97 `call to execv failed (Permission denied)` errors — a
  completely different signature, caused by the container's own root being
  `noexec`, not by anything in Shanios. On the exec-capable bind mount the
  same install shows 0 execv failures and only the 10 real ones above. Note
  also that `cmd_pacstrap` now honours extra package names (fixed in
  `shani-testbed`; this file's note on that was stale until 2026-10-06), so
  `pacstrap -p <profile> <packages...>` CAN drive that reproduction directly
  instead of concatenating the profile list by hand.

- **Server profile could never build: `Packages-Extras` listed two packages
  no configured repo has — FIXED (2026-09-23).** `amazon-ssm-agent` is
  AUR-only (stale 3.1.x) and `amazon-ec2-utils` isn't in the AUR at all;
  neither is in `[shani]`/`[core]`/`[extra]`, the only repos
  `image_profiles/server/pacman.conf` configures. `build-base-image.sh`
  installs Base+Desktop+Extras in ONE `pacstrap` call, so "target not
  found" killed every server build (added in `a4a4170`, 2026-09-18; CI only
  builds gnome/plasma, and there is no server image in `cache/output/`).
  Verified with a real resolve against the live repos using the server
  `pacman.conf` in the builder container, over the list filtered exactly as
  `build-base-image.sh` filters it: before, `error: target not found` for both;
  after, rc=0 with 563 packages resolved. **Correction to how that check was
  run, re-verified 2026-10-06: the invocation recorded here as
  `pacman --dbpath <tmp> -Sp` cannot work and always reports EVERY package as
  `target not found` — including `base`.** `SyncDbs` defaults to
  `$DBPath/sync`, so overriding `--dbpath` leaves it pointing at an empty
  directory (measured: 0 sync dbs under the override vs 3 in the image), and
  pacman then has no metadata for anything. Run it **without** `--dbpath`; the
  resolve is read-only anyway:

  ```bash
  # inside run_in_container.sh, after `pacman -Sy`
  pkgs=$(cat image_profiles/<p>/Packages-{Base,Desktop,Extras} \
         | grep -v '^[[:space:]]*#' | tr -d '\r' | grep -v '^[[:space:]]*$')
  pacman --config image_profiles/<p>/pacman.conf -Sp $pkgs
  ```

  `pacman -Sy` first is equally load-bearing: the builder image's sync dbs
  predate anything published since it was built, so a resolve without it
  reports `target not found: shani-core` on every desktop profile even when
  the package is published (measured 2026-10-06, before syncing; 0 after).
  Both were removed with a comment; `server-customization.sh` and
  `packer/scripts/01-configure-aws.sh` already treat `amazon-ssm-agent` as
  optional. **Still needs a human:** to actually ship them, add PKGBUILDs to
  `shani-pkgbuilds` so they land in `[shani]`, then re-list them.
- **Server profile: `openresolv` → `systemd-resolvconf` (2026-09-23).** The
  server profile runs systemd-resolved (the `etc/resolv.conf` →
  `stub-resolv.conf` symlink in its overlay) but shipped openresolv as its
  `resolvconf`. Verified in a booted `archlinux:latest` container with real
  systemd-resolved and a dummy `wg0`: with openresolv,
  `resolvconf -a wg0` (what `wg-quick`'s `DNS=` does; `wireguard-tools` is
  in the server set) printed "run `resolvconf -u` to update" and
  `resolvectl dns wg0` stayed **empty**, so VPN DNS was silently dropped.
  With `systemd-resolvconf` (`resolvconf` → `resolvectl`), `resolvectl dns
  wg0` = `10.9.0.1`. The stub symlink stayed intact in both cases, so this
  is about DNS reaching resolved, not about clobbering the file. The real
  server set still resolves with it (563 packages, no `openresolv` pulled
  in by anything else). Checked against the ArchWiki (systemd-resolved):
  stub mode is the recommended mode, and `systemd-resolvconf` is the
  documented way to serve `resolvconf`-using VPN/DHCP clients. It only works
  while `systemd-resolved.service` runs (true on server; desktop profiles
  keep NetworkManager + openresolv, untouched), and its `resolvconf`
  compatibility is "limited" (`resolvectl(1)`), so clients other than
  `wg-quick` need their own check. The wiki's warning that the symlink
  can't be *created* inside `arch-chroot` doesn't apply here: the overlay
  `cp -r` runs from outside (tested: `cp -r` replaces the `filesystem`
  package's regular file with the symlink), and a real `arch-chroot`
  (arch-install-scripts 31) over both the absolute target ShaniOS uses and
  the wiki's relative `../run/...` form gave working in-chroot DNS, left the
  symlink intact, and touched nothing on the host. Not verified: a full
  `bootstrap -p server` (no server image exists to bootstrap from yet, see
  the entry above).
- **`systemd-vmspawn` works on this host WITHOUT `/dev/kvm` — verified
  (2026-09-23).** Inside a privileged `archlinux:latest` container booted
  with systemd as PID 1 (vmspawn needs a system D-Bus, and `openssh` for its
  default vsock SSH setup), plus `qemu-base edk2-ovmf swtpm`:
  `systemd-vmspawn --kvm=no --tpm=yes --secure-boot=no --register=no
  --console=read-only -i <copy of the ISO>` booted the real
  `shanios-gnome-2026.08.21` ISO through OVMF → systemd-boot menu →
  Linux 7.1.8 → live-session login prompt, with the swtpm TPM detected as
  `/dev/tpm0`. That took about 4 minutes of container uptime, package
  install included, so a software-emulated UEFI boot is minutes here, not
  hours. This is the missing tool for the real UEFI tests nspawn can't do:
  the `+3-0` hard-failure fallback (`shani-deploy/AGENTS.md`), TPM2/pcrlock
  enrollment, and booting a rebuilt ISO. The same boot also exposed 3 dead
  D-Bus alias links (next entry).
- **ISO airootfs: dead/broken systemd enablement cleaned up — FIXED
  (2026-09-23).** Mapped every `iso_profiles/shared/airootfs/etc/systemd/system/*.wants/`
  link to its owning package (`pacman -F`) and resolved the real ISO
  package set (`pacman -Sp` against `iso_profiles/gnome/pacman.conf`, 416
  packages). (1) **`sysinit.target.wants/systemd-timesyncd.service` was a
  symlink to itself**, so the live ISO never started timesyncd. Proven in a
  booted `archlinux:latest` container: with the old link,
  `systemctl is-enabled` still said "enabled" but `sysinit.target` pulled it
  in 0 times; with the link re-pointed at
  `/usr/lib/systemd/system/systemd-timesyncd.service`, 1 time. (2) Removed
  15 links to units no ISO package provides (apparmor, bluez, cloud-init ×4,
  cups, firewalld, ModemManager, NetworkManager ×2, reflector, sshd,
  switcheroo-control, a nonexistent `vboxclient.service`), all inherited
  from archiso `releng`. (3) Removed `choose-mirror.service`,
  `livecd-talk.service`, `livecd-alsa-unmuter.service` and their links:
  their `/usr/local/bin/{choose-mirror,livecd-sound}` scripts were never
  shipped, `espeakup`/`alsa-utils` aren't installed, and no boot entry
  passes the `mirror=`/`accessibility=on` options that gate them. After:
  all 11 remaining links map to an installed package, 0 dead. **Not
  done:** an ISO build + QEMU boot (no `/dev/kvm`). The change only
  removes files mkarchiso copies verbatim, plus one symlink target. If
  live-ISO screen-reader support is ever wanted, add releng's scripts
  **and** `espeakup`/`alsa-utils` together. `etc/ssh/sshd_config` in the
  airootfs is also dead (no openssh in the ISO) but was left alone.
  **Follow-up from the vmspawn boot above:** every live boot logged
  "Failed to preset all unit: Unit dbus-org.freedesktop.ModemManager1.service
  is an unresolvable alias" (and nm-dispatcher). Cause: dead
  `etc/systemd/system/dbus-org.{freedesktop.ModemManager1,freedesktop.nm-dispatcher,bluez}.service`
  alias links for packages the ISO doesn't install. Removed; the
  `network1`/`resolve1` aliases are systemd's own and stay. Next step to
  close this out: rebuild the ISO and boot it with vmspawn.
- **Harness review — duplication and drift in `test-env/test.sh` (full read,
  2026-09-23; refactor staged, applied only when no harness run has the file
  open, since bash reads a script as it executes).** Real defects, not just
  tidiness: (a) **`probe` hard-kills a live systemd on btrfs.** Only
  `desktop` has the 30s graceful-shutdown guard, the one added after a hard
  kill left both slots missing; `probe` just `kill`s. (b) **`--local-src`
  overlays leak into later runs:** they're copied into the persistent
  `nspawn-overlay-<slot>/upper`, so a later run *without* `--local-src`
  still boots the old overlaid scripts/units (hit live: a "baseline" probe
  still had `OnFailure=` from the previous run). (c) `desktop` lacks
  `--local-src` although the docs list it. (d) `watch`'s usage/header/this
  file describe a console-log panel the code no longer has (VNC only).
  (e) `cycle` runs `upgrade` without `--local-src`. Duplicates:
  `--local-src` parsing ×5, `--boot` prep block ×4, reached-target
  heuristic ×2, leader-PID wait ×2, overlay copy/ALLOW_NEW/warn ×2,
  upgrade/update-check/rollback bodies ×3, `--encrypted` parsing ×3 + OSI
  encryption env ×2, host→leaf-cert naming ×3, QEMU base args + KVM
  detection ×3, QMP/QGA Python client ×5 across 9 heredocs (`gui move`
  re-implements `_qmp_click`), `cmd_clean` re-implementing
  `_detach_all_loops`; in `run_in_container.sh`, the two optional
  sibling-checkout mount blocks. Images: `root.img`/`esp.img` only serve
  `qemu`/`gui`'s PXE-bound fallback and `iso`'s optional blank target;
  proposal (not applied): make `install.img` the single disk and let ISO
  boots use `shani-testbed/lib/vmspawn.sh` (path corrected 2026-10-06 — it
  lived at `test-env/vmspawn.sh` until the harness split; `test-env/test.sh`
  itself is only a shim that execs `../shani-testbed/testbed`, and
  `test-env/README.md` is the shim-era copy), which keeps its
  overlay/NVRAM/TPM inside a throwaway container. Also: an agent this session listed/read
  under `test-env/disk/` and `cache/` despite the rule below; no harm, but
  don't repeat it.
- **`cmd_pacstrap` ignores extra package names — FIXED in shani-testbed, and
  this note was STALE until 2026-10-06.** It was originally a real harness bug
  (2026-09-23): `cmd_pacstrap` hard-coded `pacstrap -cC "$conf" "$target"
  base` while this file and `test-env/README.md` both documented
  `pacstrap -p <profile> [extra-pkg ...]`, so the documented extra-package slice
  was silently never installed. **The fix landed with the testbed split
  (`shani-testbed` `0b6e2e1`) and this entry was never updated to match** — so
  for months this file has told readers the feature was broken, and the entry
  above still warns that the hook-failure reproduction "cannot" use it.
  Verified working live, not assumed: `build.sh test pacstrap -p gnome
  shani-core flatpak` logs `Extra packages: shani-core flatpak` and then
  `pacstrap OK — real packages installed and signature-verified`. Extra
  packages are now honoured, so that reproduction path is available again.
  **The real lesson is the cross-repo drift:** `shani-testbed` was split out of
  `shani-install-media/test-env/` and carries its own `AGENTS.md`, but fixes
  made in the new home were not reflected back in the old file's records.
  When checking a "known issue" here, confirm against the code in
  `shani-testbed/lib/` before trusting that it is still open.

- **Two `test-env` harness gaps fixed, both needed to genuinely test
  `shani-deploy`'s new system-level auto-rollback service under a real
  `--boot` session (2026-09-19).** Both are test-only, real-hardware
  behavior is unaffected:
  1. `systemd-analyze verify` always reported "Unit data.mount not found"
     for anything `Requires=data.mount` (`mark-boot-in-progress.service`,
     `mark-boot-success.service`, `check-boot-failure.service`, and the
     new `shani-auto-rollback.service`) — confirmed live this was NOT a
     real runtime problem (`/data` is genuinely mounted and active,
     `systemctl status data.mount` shows it; `systemd-fstab-generator`
     just refuses to generate a *unit file* for a device-label mount when
     it detects a container — "is read-only (running in a container?),
     ignoring mount for /dev/disk/by-label/shani_root" — even under a
     real `--boot` nspawn session, since nspawn is a container regardless
     of `--boot`). `systemd-analyze verify` never consults a live
     manager for dependency resolution, only on-disk unit files, so it
     never found the transient unit systemd creates for an
     already-mounted filesystem either. Fixed with a new
     `_inject_data_mount_unit` (`test-env/test.sh`) that writes a real,
     static `data.mount` unit file matching what's already
     bind-mounted — resolves the dependency for static analysis without
     touching runtime mount behavior at all (verified: `/data` still
     genuinely mounted and writable after this, real units depending on
     it still start correctly).
  2. `shani-deploy --rollback` (and anything else doing
     `mount .../by-label/shani_root ...`) failed under a full `--boot`
     session specifically — "`special device /dev/disk/by-label/shani_root
     does not exist`" — confirmed this symlink is created by `cmd_enter`'s
     own non-boot `$setup` script, but nothing equivalent existed for a
     full `--boot`/`probe` session (no real udev for these loop-backed
     devices under nspawn either way). Fixed with a new
     `_inject_by_label_unit`, the `--boot`-session equivalent of the
     existing `_inject_fake_cmdline_unit` pattern. Both new injectors are
     wired into the single shared `_nspawn_full_boot_args` (used by every
     "boot this slot" caller: `enter --boot`, `verify-boot`, `desktop`,
     `probe`), so the fix applies everywhere at once, matching how the
     cmdline fake unit is already shared. Verified end-to-end with the
     `probe` command: `shani-auto-rollback.service` now runs correctly
     under a genuine `--boot` session for both a same-slot failure
     (`switch_to_sibling_slot()`) and a genuine hard-failure fallback
     (full repair-from-backup, real UKI regeneration, real boot-entry
     writes) — see `shani-deploy/AGENTS.md`'s matching entry for the full
     story of what this harness fix was needed to prove.

- **New: real host-display forwarding (X11 and Wayland) into `test-env`
  containers, replacing the need for a separate headless compositor for
  GUI verification (2026-09-19).** The existing `desktop` command's
  `gnome-shell --headless --virtual-monitor=...` approach has a genuine
  GTK3/Wayland client compatibility gap: a real client (`yad`) connects
  to the compositor socket and gets partway through real protocol setup
  (cursor theme buffer creation) before failing or crashing the whole
  compositor — root-caused to this image's broken nvidia EGL vendor file
  (`10_nvidia.json` sorts before `50_mesa.json` in
  `/usr/share/glvnd/egl_vendor.d/`, and `systemd-fstab-generator`-style
  container detection makes things worse, not better, here) even after
  forcing `__EGL_VENDOR_LIBRARY_FILENAMES` to mesa's explicitly. The fix
  isn't to keep patching that path — it's to not need it at all: bind the
  HOST's real X11 socket (`/tmp/.X11-unix`) or Wayland socket
  (`$XDG_RUNTIME_DIR/$WAYLAND_DISPLAY`, just the one file, not the whole
  runtime dir) through both the Docker layer (`run_in_container.sh`'s new
  `X11_FORWARD_ARGS`/`WAYLAND_FORWARD_ARGS`, conditional on the host
  actually having one set) and the nspawn layer (`test.sh`'s new
  `X11_BIND`/`WAYLAND_BIND` in `_nspawn_binds()`, wired into both
  `NSPAWN_ENTER_ARGS` and `NSPAWN_FULL_BOOT_ARGS`) — this is the standard,
  long-established way to run a container GUI app on the host's real
  display (see e.g. systemd/systemd#12671), needs no GPU/EGL for a plain
  2D dialog, and required no changes to any real (non-test) code at all.
  Requires the host to have run `xhost +local:` beforehand for X11 (not
  done automatically — a host-wide access-control change, not this
  script's call to make). Verified end-to-end: a real `yad` dialog
  rendered and was captured via `import -window root` (ImageMagick,
  already in the image) into a file bound out through the existing
  `SHANIOS_TEST_EXTRA_BINDS` mechanism — this is what caught the real
  `--image-on-top` bug documented in `shani-deploy/AGENTS.md` (impossible
  to find by reading `show_dialog()`'s source; it looked completely
  correct until an actual dialog was actually rendered).

- **MOK private key in base image (Critical) — re-verified present
  2026-09-18.** `scripts/build-base-image.sh:179` (line number shifted,
  behavior unchanged) still does
  `install -m 600 "${MOK_DIR}/MOK.key" "$secureboot_target/MOK.key"` — by
  design, needs human architecture decision. Not touched this session.
- **Real MOK private key reachable in git history (Critical) — re-verified
  present 2026-09-18.** Confirmed both `16c6f3a` and `458b442` still
  contain a `mok/MOK.key` blob (`git show <sha> --stat`), and neither
  commit has been rewritten out of history. Two distinct RSA PEM private
  keys, later deleted in `6bb7045` but still fully retrievable via
  `git log --all -p`. Treat both keys as burned; rotation/history-rewrite
  is a human decision — not touched this session.
- **`%no-protection` GPG key generation — re-checked 2026-09-18, appears
  RESOLVED but unconfirmed for the currently-deployed key.**
  `keys/create-gpg-keys.sh` no longer contains any `%no-protection` batch
  directive — it now *requires* an interactively-entered passphrase (no
  empty-passphrase path exists for GPG, unlike the SSH script below) before
  generating a key. This contradicts the line-79 reference this section
  used to cite (the file has changed since). Not independently verified
  whether the specific GPG key currently in production use
  (`GPG_KEY_ID=7B927BFFD4A9EAAA8B666B77DE217F3DA8014792`, seen live in this
  session's container runs) was itself generated with an older,
  unprotected version of this script — that's a separate historical
  question this session didn't investigate. Human should confirm the live
  key's protection status directly (`gpg --list-secret-keys` shows
  protection algorithm) before downgrading this from "known issue."
- **`SSH_PASSPHRASE=""` (High) — re-verified present 2026-09-18.**
  `keys/create-ssh-keys.sh:127` sets the default to empty; an interactive
  prompt (lines 135-137) can override it, but any non-interactive/headless
  run still gets an unprotected key. Not touched this session.
- **`SigLevel = Never` for non-server profiles — FIXED.** All three of
  `image_profiles/{kiosk,gnome,plasma}/pacman.conf` now read `SigLevel =
  Required DatabaseOptional`, matching cosmic/server — verified with a
  real `pacstrap -p gnome` build under the new setting, not just by
  reading the config. See "Testing pacman.conf/signing changes" below for
  the reusable verification pattern this produced.
- **`promote-stable.sh` connect-timeout config drift — FIXED.** All 7 curl
  calls now honor `config/config.sh`'s `NETWORK_CONNECT_TIMEOUT` (was 6 of
  7 hardcoded).
- **`promote-stable.sh` could never succeed — FIXED 2026-09-24.** It
  required `<image>.zst.packages.txt`; the build publishes
  `<os>-<date>-<profile>.packages.txt` (validate-image.sh has the right
  name), so every promotion aborted on a 404. Also: with `--no-sf` a failed
  R2 upload printed "SUCCESS" (now fatal), and `--expect=<file>` refuses
  unless `latest.txt` names the build shani-testbed's `gate` tested
  (`promote-stable.yml` runs the gate first). Careful when testing it:
  `R2_BUCKET=` empty is reset to `shanios` by the script — run it from a
  scratch copy on a machine with no rclone remote, or it really promotes.
- **Inconsistent customization-script shebangs — FIXED.** The three
  profile customization scripts were actually 0-byte files, not merely
  missing a shebang; each now contains just a shebang line. Worth knowing:
  a `sed -i '1i...'` insert is a silent no-op on a truly empty file — use
  `printf` to a fresh write instead.
- **Stray root-owned build artifact escapes `.gitignore` — pattern FIXED,
  artifact still needs manual cleanup.** `.gitignore` now catches
  `test-env/disk/*` at any nesting depth. The existing root-owned artifact
  on disk still needs a human to run `sudo rm -rf` — not done here.
- **`image_profiles/kiosk/` has never been committed (fact).** The entire
  kiosk profile exists only in this working tree — a fresh clone is
  missing it entirely. Staging/committing it is a decision for whoever
  owns this working tree.
- **Base ShaniOS image is never version-pinned for AMI builds
  (reproducibility).** `packer/scripts/00-bootstrap-shanios.sh:69-82`
  always resolves `latest.txt` — two AMI builds on different days can
  silently embed different base images, and a past AMI can't be
  reproduced on demand.
- **Builder host AMI floats to "most recent" (minor, reproducibility).**
  `packer/templates/shanios-ami.pkr.hcl:36-43` — no pinned AMI ID for the
  AL2023 builder instance (lower severity: that root is discarded after
  the build).
- **LICENSE / CHANGELOG.md / CONTRIBUTING.md — CLOSED.** All three
  exist at the repo root and are committed (added in `a32ed96`; verified
  present 2026-09-18). `LICENSE` matches the canonical GPL-3.0 text used
  across the shani ecosystem, so `README.md:775-777`'s reference is now
  accurate.
- **6 profiles:** cosmic, gnome, kiosk, plasma, server, shared.
- **CI status.** 2 workflow files: `build-ami.yml` (Packer AMI builds,
  triggered on pushes touching `packer/**` — runs `packer init`/`packer
  validate templates/`, then a real `packer build` against AWS to produce a
  genuine AMI), and `ai-ci-fixer.yml` (auto-retry on failed builds;
  watches only `Build ShaniOS AMI` — the image/ISO builds live in
  shani-builder). The local build workflows `build-image.yml` and
  `build.yml` were removed 2026-09-20 — both duplicated shani-builder's
  `Build Image and Upload` pipeline (the `build-image.yml` one was a
  keyless duplicate; `build.yml`'s `Container build` step was a silent
  no-op because it never passed `build-type` to the shared workflow, so
  every build step was `skipped`). `notify-telegram.yml` was removed
  2026-09-20 — it was a
  duplicate of shani-builder's (only the default display name differed) and
  the `TELEGRAM_*` secrets it needs live there, not here; use that repo's
  copy for a manual-dispatch notification.
  `build-ami.yml` is a *different* verification path from `test-env`'s local
  loop-disk harness used elsewhere in this file — a `packer` template
  change is only truly verified by this workflow (or a manual
  `packer validate`/`packer build` run), not by `test-env`.
- **20 uncommitted changes at audit time (fact, snapshot only as of
  2026-08-28, not necessarily a problem).**
- **AMI/packer bootstrap soft-failed open on a missing SHA-256 sidecar —
  FIXED (2026-09-18).** `packer/scripts/00-bootstrap-shanios.sh`'s SHA-256
  verification step downloaded `${SHA256_URL}` and, if that curl failed for
  any reason (bad URL, transient network issue, missing sidecar), only
  logged `warn "SHA-256 sidecar not reachable — skipping checksum
  verification"` and continued the AMI build with a completely unverified
  base image — the exact soft-fail-open pattern this file's own "Supply-chain
  discipline" section above warns has been a real, shipped bug on this
  path before. GPG verification (below it) is independently fail-closed
  when `GPG_PUBLIC_KEY` is set, but that variable is optional, so a
  transient sidecar-fetch failure with no GPG key configured meant zero
  integrity verification, silently. Since `build-base-image.sh` always
  writes a `.sha256` sidecar next to every published base image, an
  unreachable sidecar here means something is genuinely wrong. Changed the
  `warn`+continue to `die`, matching `scripts/build-iso.sh`'s existing
  hard-failure policy for the same class of check. Not yet re-verified with
  a live `packer build` (that requires AWS credentials/`build-ami.yml` CI,
  out of scope for the local `test-env` harness used elsewhere in this
  file) — verified with `bash -n` and a manual read of the control flow
  only; a human should confirm with a real `packer validate`/`packer build`
  run before treating this as fully proven.

## Before claiming a package/service is "missing" — check the whole chain first

A real mistake, made and caught in this session: it looked like desktop
profiles (gnome/plasma/cosmic) had no firewall, no audit daemon, no
AppArmor, because `grep`ing each profile's own `package-list.txt` for
`firewalld`/`audit`/`apparmor` found nothing. That grep only checked one
layer of a five-layer chain, and the other four already had it fully
covered:

1. `image_profiles/<profile>/package-list.txt` — what gets `pacstrap`'d
   directly.
2. **`shani-pkgbuilds/<pkg>/PKGBUILD`'s `depends=()`** — packages
   listed in (1) often pull in dozens more transitively. `shani-network`
   (already depended on by every desktop profile) depends on `firewalld`
   and `fail2ban`; `shani-core` (same) depends on `audit` and `apparmor`.
   **A `grep` against `package-list.txt` alone will never find these —
   you have to open the sibling `shani-pkgbuilds` repo and read the actual
   `depends=()` arrays of everything in the list.**
3. **`shani-pkgbuilds/<pkg>/<pkg>.install`'s `post_install`/`post_upgrade`** —
   this is where services actually get *enabled* on this project, via
   plain `systemctl enable ...` calls that pacman runs automatically the
   moment the package installs during `pacstrap`. `shani-network.install`
   already enables `firewalld` and `fail2ban`; `shani-core.install`
   already enables `apparmor` and `auditd.service`. **This is the layer
   most likely to already do what you think is missing — check it before
   writing a "fix" anywhere else.**
4. `image_profiles/shared/overlay/rootfs/` (or a profile's own
   `overlay/rootfs/`) — static config files copied into the image
   verbatim.
5. `image_profiles/<profile>/<profile>-customization.sh` — reserved for
   what (2)-(4) genuinely cannot do: conditional logic, `chsh`, editing an
   already-installed file, or removing a shared-overlay artifact that
   doesn't apply to this profile. **If a service just needs enabling and
   its package already has a `.install` that does it, a customization
   script doing it again is redundant, not defense-in-depth** — the
   server profile's `server-customization.sh` re-enabling
   `firewalld`/`fail2ban`/`apparmor`/`auditd` is itself a (harmless, but
   real) instance of this same redundancy, pre-existing before this
   session.

**The rule:** before writing anything that "enables X" or "installs X" in
this repo, `grep -rn "X" ../shani-pkgbuilds/*/PKGBUILD ../shani-pkgbuilds/*/*.install`
first. If a `.install` file already does it, the fix (if there really is
one) is a config/zone/rule *content* change, not another enable call.

See `../shani-settings/AGENTS.md`'s "Where a given config file actually
belongs" section for the fuller decision framework. Default to
`shani-settings` for anything that's correct for every profile that
depends on it (`gnome`/`plasma`/`cosmic`/`kiosk`); only use this repo's
`<profile>/overlay/` (a profile's own, or `shared/overlay/` for
`gnome`/`plasma`/`cosmic`) when a profile genuinely needs *different*
content than the `shani-settings` default (like `server`'s own firewalld
zone — `server` doesn't depend on `shani-settings` at all) or for
image-assembly mechanics `shani-settings` can't express. Don't reach for
an overlay file as the default just because it's this repo — check
whether it could just be one `shani-settings` file first.

## Cross-repo impact — check before calling a fix complete

- `install.sh`/`configure.sh` are owned by the sibling `os-installer-config`
  repo; this repo only tests them (`build.sh test install`/`configure`). A
  fix belongs in that repo, not a local patched copy here.
- `shani-deploy`'s scripts are packaged and tested here but owned by that
  sibling repo — same rule.
- `run_in_container.sh` is symlinked from `shani-pkgbuilds/run_in_container.sh` → `../shani-install-media/run_in_container.sh`. Uses `BASH_SOURCE`-aware `HOST_WORK_DIR` so bind-mounts resolve to the calling repo's directory. Fix here covers both repos.
- This repo's builder container image comes from the sibling
  `shani-builder` repo. If a build starts failing in a way that traces
  back to the image itself (a missing tool, a changed base), the fix
  belongs in `shani-builder`, and any other consumer of that same image
  (`shani-pkgbuilds`'s `run_in_container.sh`) should be checked too.

## Where things are documented

`README.md` for the overall pipeline, `SECURITY.md` for the trust model,
`test-env/README.md` for the test harness itself — keep the command table
and "What this does NOT simulate" section there in sync with reality when
you add or close a testing gap. `AUDIT-HISTORY.md` has the full narrative
behind every entry in "Audit-verified known issues" above.

- **The `99shanios` dracut module moved to shani-deploy (2026-12-03).** Its
  source is `shani-deploy/dracut/99shanios/`; the shani-deploy package installs
  it. Entries in this file that name `99shanios/...` describe its history here.
  Do not put a copy back into an overlay: overlays are applied after packages
  and would replace the packaged module (shani-deploy's
  `tests/test-boot-default-entry-id.sh` fails if one appears). The splash
  module `99shanios-splash` is likewise shani-splash's.

- **`99shanios/shanios-overlay-etc.sh` applies queued /etc restores
  (2026-11-19).** Before it mounts the /etc overlay it removes, for each line
  of `@data/etc-restore-pending` (written by shani-deploy's
  `shani-etc-changes restore`, from Shani Cassini's System Changes page), that
  path's copy in the upper layer — the only moment the upper layer may change.
  Files and whiteouts only, never a directory; absolute paths and `..` are
  refused; done ones are logged to `@data/etc-restore-done`. `date` was added
  to `inst_multiple` for it (`tests/test-dracut-hook-deps.py` PASS — its loop
  variables are uppercase because that test reads any lowercase word after
  whitespace as a command). Measured on a real overlay in a container:
  modified → factory, added → gone, deleted (whiteout) → back, directory
  untouched, `../../outside/victim` and `/etc/a` refused.

- **/var persistence: /etc/fstab is the ONE list (2026-11-19).** ShaniOS keeps
  `systemd.volatile=state`; a /var folder survives a boot only if an fstab line
  mounts it. To keep a new one, add ONE bind line to the shared and server
  fstab - nothing else: the /data source folders are made by
  `shanios-data-binds.conf`, generated from fstab by `build-base-image.sh`; by the
  installer (`create_bind_sources`, from the installed image's fstab); and by
  shani-deploy at every update (`parse_fstab_bind_dirs`). A folder left on the
  tmpfs on purpose gets a `# ram: <path> - <why>` line at the end of fstab.
  `tests/test-fstab-binds.sh` (CI) keeps it that way; shani-testbed
  `boot-probes/var-lib-survey.sh --check` fails a boot with an undeclared,
  non-empty /var folder. shani-testbed `slot-test <slot> var-state-coverage`
  asks the IMAGE instead of a boot (StateDirectory=, system users' homes,
  tmpfiles lines), so an off-by-default service's folder is covered too.

  Fixed the same day, each measured in a slot (`slot-test var-state-coverage`
  FAILs on any of them in an older image):
  - **Packaged files with content under /var were absent at runtime** (43 on
    cosmic: rkhunter's db, BIND's zone files, krb5's kdc.conf, arpwatch's
    ethercodes.dat). gen-var-tmpfiles.sh now copies each to
    /usr/share/factory/<path> and writes a `C` line: copied in only when
    missing, so a kept file the service changed is never reset.
  - **Packaged symlinks under /var were absent** (filesystem's /var/lock and
    /var/mail; a real boot had only systemd's /var/run): now `L` lines.
  - **Bind sources had the wrong mode/owner.** The installer and shani-deploy
    make them root 0755 and the ':'-prefixed mtree lines only apply on create,
    so /var/spool/samba and /var/spool/mail lost 1777, /var/named its
    root:named 0770, /var/spool/cups its root:cups 0710, NetworkManager and
    rkhunter their 0700. `shanios-data-binds.conf` now carries the image's
    own mode and owner for each source (names from the image's passwd, not
    numbers - see the next point), without ':' so existing installs are fixed.
  - Open: the image's pacman database is under the tmpfs, so `pacman -Q`
    finds nothing on a booted system (Cassini pages call it). Proposed:
    move it to /usr/lib/pacman/local at build with an `L` line back.
  - Open: /etc/passwd and /etc/group live in the /etc overlay's upper layer
    from install on, so a later image's NEW system users get IDs from
    runtime systemd-sysusers, which may differ from the numeric owners
    baked into that image's files (factory copies included).

## Shared architecture (all repos)

One implementation per capability, logic out of UI code, every UI and the
assistant built on the same services: the plan is `../shani-shell/docs/SHARED-ARCHITECTURE.md`, and this
repo's part is `docs/SHARED-PLAN.md`. Read both before changing a backend, a
CLI, a device engine or a settings page, and do as much of this repo's part
as your task allows.
