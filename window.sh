#!/bin/bash
# Installs goadr on a system with a Wayland session and takes a picture of its window.
set -eu
pacman -Syu --noconfirm --needed sway grim foot curl fontconfig freetype2 libxcb libxkbcommon libxkbcommon-x11 wayland vulkan-icd-loader vulkan-swrast ttf-dejavu >/dev/null
# A container may not give it the right to a higher priority.
setcap -r /usr/bin/sway
useradd -m somebody
mkdir -p /run/somebody /out && chown somebody /run/somebody /out && chmod 700 /run/somebody
cat >/tmp/session.sh <<'S'
export XDG_RUNTIME_DIR=/run/somebody WLR_BACKENDS=headless WLR_LIBINPUT_NO_DEVICES=1 WLR_RENDERER=pixman SHELL=/bin/bash
cd ~
echo 'output HEADLESS-1 resolution 1400x900' >sway.conf
sway -c ~/sway.conf >/out/sway.log 2>&1 &
sleep 3
export WAYLAND_DISPLAY=$(cd $XDG_RUNTIME_DIR && ls | grep -E '^wayland-[0-9]+$' | head -1)
echo "Wayland: $WAYLAND_DISPLAY"
sh /here/install.sh --yes
cat ~/.local/share/applications/goadr.desktop
~/.local/bin/goadr >/out/goadr.log 2>&1 &
sleep 12
grim /out/window.png
pgrep -a goadr
swaymsg -s $(ls $XDG_RUNTIME_DIR/sway-ipc.*) -t get_tree | grep -E '"(app_id|name)"'
pgrep goadr-app >/dev/null
S
su somebody -c 'bash -e /tmp/session.sh' || { cat /out/goadr.log /out/sway.log; exit 1; }
