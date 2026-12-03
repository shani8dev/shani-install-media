#!/bin/bash
# Kiosk profile: wire the ephemeral-home units into sysinit.target.
# $1 = image rootfs mountpoint
set -euo pipefail
SUBVOL_MOUNT="${1:?usage: kiosk-customization.sh <rootfs-mount>}"
WANTS="${SUBVOL_MOUNT}/etc/systemd/system/sysinit.target.wants"
install -d "$WANTS"
ln -sfn ../systemd-kiosk-user.service   "$WANTS/systemd-kiosk-user.service"
ln -sfn ../systemd-kiosk-config.service "$WANTS/systemd-kiosk-config.service"

# The kiosk session is gdm autologin (etc/gdm/custom.conf), but nothing
# enabled gdm: the image booted to a text getty on tty1. gdm also takes the
# boot splash over without a text flash (it Conflicts= plymouth-quit).
ln -sfn /usr/lib/systemd/system/gdm.service \
  "${SUBVOL_MOUNT}/etc/systemd/system/display-manager.service"
