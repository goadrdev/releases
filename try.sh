#!/bin/sh
# Goes through a whole life of goadr on a system that has nothing of it yet.
set -eu
command -v curl >/dev/null || command -v wget >/dev/null || {
    if command -v apt-get >/dev/null; then apt-get update -qq && apt-get install -yqq curl ca-certificates >/dev/null
    elif command -v zypper >/dev/null; then zypper -qn install curl >/dev/null
    elif command -v xbps-install >/dev/null; then xbps-install -Syu xbps >/dev/null; xbps-install -Sy curl tar gzip >/dev/null
    fi
}
export WAYLAND_DISPLAY=wayland-0
sh /here/install.sh --dry-run
sh /here/install.sh --yes
"$HOME/.local/bin/goadr" version
"$HOME/.local/bin/goadr" list
sh /here/install.sh --yes
sh /here/install.sh --list
sh /here/install.sh --uninstall --yes
[ ! -e "$HOME/.local/bin/goadr" ]
[ -d "$HOME/.goadr/core" ]
echo "all of it works"
