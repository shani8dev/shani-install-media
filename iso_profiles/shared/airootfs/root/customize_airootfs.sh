#!/bin/bash
# Create a new user 'shani' with a home directory, add to wheel, and set shell to /bin/bash.
useradd -m -G wheel -s /bin/bash shani
echo "shani:shani" | chpasswd
echo "shani ALL=(ALL) NOPASSWD: ALL" >> /etc/sudoers

# Enable greetd service.
systemctl enable greetd

# Boot splash: shani-splash's shani-osk theme (etc/plymouth/plymouthd.conf,
# mkinitcpio hook `shani-splash`), the same one the installed system uses.

# Read and immediately remove the injected profile marker (written by build-iso.sh)
PROFILE=$(cat /etc/shani-build-profile 2>/dev/null || echo "gnome")
rm -f /etc/shani-build-profile

# Profile-specific customizations
if [[ "$PROFILE" == "cosmic" ]]; then
    # Don't skip user and region in installer for cosmic
    sed -i 's/^skip_user: *yes/skip_user: no/' /etc/os-installer/config.yaml
    sed -i 's/^skip_region: *yes/skip_region: no/' /etc/os-installer/config.yaml
fi
