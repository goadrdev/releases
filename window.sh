#!/bin/bash
# Installs goadr on a system with a Wayland session and takes a picture of its window.
set -eu
if command -v pacman >/dev/null; then
    pacman -Syu --noconfirm --needed sway grim foot curl fontconfig freetype2 libxcb libxkbcommon libxkbcommon-x11 wayland vulkan-icd-loader vulkan-swrast ttf-dejavu >/dev/null
elif command -v apt-get >/dev/null; then
    apt-get update -qq
    DEBIAN_FRONTEND=noninteractive apt-get install -yqq sway grim curl ca-certificates procps libcap2-bin libfontconfig1 libfreetype6 libxcb1 libxkbcommon0 libxkbcommon-x11-0 libwayland-client0 libvulkan1 mesa-vulkan-drivers fonts-dejavu-core >/dev/null
elif command -v dnf >/dev/null; then
    dnf -qy install epel-release >/dev/null
    dnf -qy --allowerasing install sway grim curl procps-ng libcap fontconfig freetype libxcb libxkbcommon libxkbcommon-x11 libwayland-client vulkan-loader mesa-vulkan-drivers dejavu-sans-mono-fonts >/dev/null
elif command -v apk >/dev/null; then
    apk add -q sway grim curl procps libcap shadow fontconfig freetype libxcb libxkbcommon libxkbcommon-x11 wayland-libs-client vulkan-loader mesa-vulkan-swrast font-dejavu
fi
# A container may not give it the right to a higher priority.
setcap -r /usr/bin/sway 2>/dev/null || true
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
su -s /bin/bash somebody -c 'bash -e /tmp/session.sh' || { cat /out/goadr.log /out/sway.log; exit 1; }
