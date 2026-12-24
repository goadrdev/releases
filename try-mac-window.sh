#!/bin/sh
# Installs goadr on a Mac, opens the app and takes a picture of the screen.
set -eu
here=$(cd "$(dirname "$0")" && pwd)
sh "$here/install.sh" --yes
codesign --verify "$HOME/.goadr/bin/goadr-core" && echo "the core is signed"
"$HOME/.local/bin/goadr" new bash </dev/null
"$HOME/.local/bin/goadr"
sleep 15
mkdir -p "$here/out"
screencapture -x "$here/out/window.png" || true
ps -axo pid,command | grep '[g]oadr'
pgrep -f 'goadr.app/Contents/MacOS/goadr-app' >/dev/null
sh "$here/install.sh" --uninstall --yes
[ ! -e "$HOME/Applications/goadr.app" ]
if pgrep -f goadr-app; then echo 'the app still runs' && exit 1; fi
[ ! -e "$HOME/Library/Application Support/goadr" ]
