#!/bin/sh
# Goes through a whole life of goadr on a system that has nothing of it yet.
set -eu
command -v curl >/dev/null || command -v wget >/dev/null || {
    if command -v apt-get >/dev/null; then apt-get update -qq && apt-get install -yqq curl ca-certificates >/dev/null
    elif command -v zypper >/dev/null; then zypper -qn install curl >/dev/null
    elif command -v xbps-install >/dev/null; then xbps-install -Syu xbps >/dev/null; xbps-install -Sy curl tar gzip >/dev/null
    fi
}
[ -d /here ] || here=$(cd "$(dirname "$0")" && pwd)
export WAYLAND_DISPLAY=wayland-0
sh "${here:-/here}/install.sh" --dry-run
sh "${here:-/here}/install.sh" --yes
"$HOME/.local/bin/goadr" version
"$HOME/.local/bin/goadr" list
# A session, in a terminal of its own.
number=$("$HOME/.local/bin/goadr" new sleep 300 </dev/null | tail -1)
"$HOME/.local/bin/goadr" list | grep "is running"
pid_of_it() { ! command -v pgrep >/dev/null || pgrep -f 'sleep 300' | head -1; }
before=$(pid_of_it)
sh "${here:-/here}/install.sh" --yes
sleep 2
"$HOME/.local/bin/goadr" list | grep "is running"
[ "$(pid_of_it)" = "$before" ]
echo "session $number went on through the update"
sh "${here:-/here}/install.sh" --list
sh "${here:-/here}/install.sh" --uninstall --yes
[ ! -e "$HOME/.local/bin/goadr" ]
[ -d "$HOME/.goadr/core" ]
echo "all of it works"
