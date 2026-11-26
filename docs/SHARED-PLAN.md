# shani-install-media: its part of the shared architecture

The plan for all repos is `../shani-shell/docs/SHARED-ARCHITECTURE.md` (https://github.com/shani8dev/shani-shell/blob/master/docs/SHARED-ARCHITECTURE.md). Read it first; its rules apply
here. This file is only this repo's part; change the plan there, not here.

**Role:** images: niri gets no GTK from our packages.

**Do as much of this as your task allows** (never breaking a consumer), and
add a line to the plan's Status section when you finish something:

- After phases 4-5, niri lists only the command/engine packages; GNOME/Plasma/COSMIC add the `-gtk` UIs.
- Third-party Flatpaks (Boxes, Connections, games) are separate decisions, not part of this plan.
