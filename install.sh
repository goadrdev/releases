#!/bin/sh
# The goadr installer.
#
#   curl -fsSL https://goadrdev.github.io/install.sh | sh
#       interactive: shows what will be installed and where, and lets you change it
#
#   curl -fsSL https://goadrdev.github.io/install.sh | sh -s -- --yes
#       non-interactive: standard installation, see --help for options
#
# Everything is installed for the current user, without sudo, into one folder (~/.goadr):
#   bin       programs; the only part an update replaces
#   core      sessions, history and settings
#   install   what was installed, and where
set -eu

version=${GOADR_VERSION:-v0.1.0-alpha.2}
from=${GOADR_FROM:-https://github.com/goadrdev/releases/releases/download/$version}
site=https://goadrdev.github.io
tools_file=
desktop_file=

root=$HOME/.goadr
home=
bin=$HOME/.local/bin
data=${XDG_DATA_HOME:-$HOME/.local/share}
entry=$data/applications/goadr.desktop
mac_app=$HOME/Applications/goadr.app
case $(uname -s) in
Darwin) kernel=macos ;;
FreeBSD) kernel=freebsd ;;
*) kernel=linux ;;
esac
icon=$data/icons/hicolor/256x256/apps/goadr.png

# "app" is the desktop app, "entry" its place in the launcher, "path" the line for the shell.
extras=
asks=yes
does=install
work=
child=
raw=no
is_there=no
had= was= old_bin=
newline='
'
escape=$(printf '\033')
return=$(printf '\r')

usage() {
    cat <<EOF
goadr installer ${version}

Usage:
  curl -fsSL $site/install.sh | sh                        interactive
  curl -fsSL $site/install.sh | sh -s -- --yes [options]  non-interactive

Options:
  -y, --yes               Run without prompts, using defaults and the options below
      --install-dir DIR   Install location                       [default: ~/.goadr]
      --bin-dir DIR       Location of the goadr command          [default: ~/.local/bin]
      --version VERSION   Install a specific version             [default: $version]
      --no-desktop        Command-line tool only, without the desktop app
      --no-desktop-entry  Do not add goadr to the application launcher
      --no-modify-path    Do not change your shell profile
      --dry-run           Show what would be installed, then exit
      --list              List all installed files and folders
      --uninstall         Remove goadr; your data is kept unless you choose otherwise
  -h, --help              Show this help

Environment variables:
  GOADR_INSTALL_DIR, GOADR_BIN_DIR, GOADR_VERSION, GOADR_NO_MODIFY_PATH=1
EOF
}

# ---- What it looks like

set_style() {
    bold='' dim='' green='' yellow='' red='' bright='' off='' wrap='' nowrap='' hide='' show='' clear=''
    if [ "$looks" = yes ]; then
        clear="$escape[K" nowrap="$escape[?7l" wrap="$escape[?7h"
        hide="$escape[?25l" show="$escape[?25h"
        off="$escape[0m" bold="$escape[1m"
        if [ -z "${NO_COLOR:-}" ]; then
            dim="$escape[90m" bright="$escape[1;97m"
            green="$escape[32m" yellow="$escape[33m" red="$escape[31m"
        else
            dim="$escape[2m" bright="$escape[1m"
        fi
    fi
    case ${LC_ALL:-${LC_CTYPE:-${LANG:-}}} in
    *[Uu][Tt][Ff]8* | *[Uu][Tt][Ff]-8*)
        rail='│' first='┌' last='└' now='◆' done='◇' tick='✓' cross='✕' note='▲'
        on='◼' empty='◻' picked='●' other='○' full='━' rest='─' dot='·' arrow='→' keys_shown='↑↓'
        ;;
    *)
        rail='|' first='+' last='+' now='*' done='o' tick='+' cross='x' note='!'
        on='[x]' empty='[ ]' picked='(x)' other='( )' full='#' rest='-' dot='-' arrow='->' keys_shown='up/down'
        ;;
    esac
}

say() { printf '%s\n' "$*"; }
line() { printf '%s%s%s  %s\n' "$dim" "$rail" "$off" "$*"; }
gap() { printf '%s%s%s\n' "$dim" "$rail" "$off"; }
end() { printf '%s%s%s  %s\n\n' "$dim" "$last" "$off" "$*"; }
head_line() { printf '%s%s%s  %s%s%s\n' "$2" "$1" "$off" "$bold" "$3" "$off"; }
good() { line "$green$tick$off $*"; }
careful() { line "$yellow$note$off $*"; }

short() { # path
    case $1 in
    "$HOME") printf '~' ;;
    "$HOME"/*) printf '~%s' "${1#"$HOME"}" ;;
    *) printf '%s' "$1" ;;
    esac
}

banner() {
    say
    if [ "$rail" = '│' ] && [ "$columns" -ge 76 ] && [ "$lines" -ge 34 ] && [ -z "${NO_COLOR:-}" ] && has_greys; then
        # Two rows of the icon in each line, as the upper and the lower half of a sign.
        printf '%s\n' "$art" | awk -v e="$escape" -v name="${bright}goadr$off  $dim$version$off" '
            function grey(c) { return index("abcdefghijklmnopqrstuvwx", c) + 231 }
            { row[NR] = $0 }
            END {
                for (y = 1; y <= NR; y += 2) {
                    out = "  "
                    for (x = 1; x <= length(row[y]); x++) {
                        a = substr(row[y], x, 1); b = substr(row[y + 1], x, 1)
                        if (a == "." && b == ".") out = out e "[0m "
                        else if (b == ".") out = out e "[0;38;5;" grey(a) "m▀"
                        else if (a == ".") out = out e "[0;38;5;" grey(b) "m▄"
                        else out = out e "[38;5;" grey(a) ";48;5;" grey(b) "m▀"
                    }
                    out = out e "[0m"
                    line = (y + 1) / 2
                    if (line == 6) out = out "    " name
                    if (line == 7) out = out "    Take your agents by the horns."
                    print out
                }
            }'
    else
        say "  ${bright}goadr$off  $dim$version$off"
        say "  Take your agents by the horns."
    fi
    say
}

has_greys() { [ "$(tput colors 2>/dev/null || echo 256)" -ge 256 ]; }

# ---- Asking

open_keys() {
    # The script itself may come through the standard input.
    exec 3</dev/tty
    before=$(stty -g <&3)
}

start_raw() {
    raw=yes
    stty -icanon -echo -icrnl min 1 time 0 <&3
    printf '%s%s' "$hide" "$nowrap"
}

end_raw() {
    if [ $raw = yes ]; then
        raw=no
        stty "$before" <&3
        printf '%s%s' "$wrap" "$show"
    fi
}

keys=
next_key() {
    if [ -z "$keys" ]; then
        keys=$(dd bs=64 count=1 <&3 2>/dev/null) || true
    fi
    case $keys in
    '') key=lost ;;
    "$escape[A"* | "${escape}OA"*) key=up keys=${keys#???} ;;
    "$escape[B"* | "${escape}OB"*) key=down keys=${keys#???} ;;
    "$escape["* | "${escape}O"*) key=unknown keys= ;;
    "$escape"*) key=leave keys= ;;
    "$return"*) key=enter keys=${keys#?} ;;
    ' '*) key=space keys=${keys#?} ;;
    k*) key=up keys=${keys#?} ;;
    j*) key=down keys=${keys#?} ;;
    q*) key=leave keys=${keys#?} ;;
    a*) key=all keys=${keys#?} ;;
    [1-9]*) key=${keys%"${keys#?}"} keys=${keys#?} ;;
    *) key=unknown keys=${keys#?} ;;
    esac
}

has() { # list, word
    case " $1 " in *" $2 "*) return 0 ;; esac
    return 1
}

without() { # list, word
    kept=
    for word in $1; do [ "$word" = "$2" ] || kept="$kept $word"; done
    printf '%s' "${kept# }"
}

with() { # list, word
    kept=$(without "$1" "$2")
    printf '%s' "${kept:+$kept }$2"
}

# Items are lines of "name|what is shown|more about it". What was chosen is in $answer.
choose() { # one or many, title, items, answer, what q answers instead of leaving
    kind=$1 title=$2 items=$3 answer=$4 otherwise=${5:-}
    count=$(printf '%s\n' "$items" | wc -l)
    count=$((count)) at=1 drawn=0 hint='' wide=0 number=0
    while IFS='|' read -r name shown more; do
        number=$((number + 1))
        [ $kind = many ] || [ "$name" != "$answer" ] || at=$number
        [ ${#shown} -le $wide ] || wide=${#shown}
    done <<EOF
$items
EOF
    start_raw
    while :; do
        draw_choice
        next_key
        hint=
        case $key in
        up) at=$((at > 1 ? at - 1 : count)) ;;
        down) at=$((at < count ? at + 1 : 1)) ;;
        [1-9]) [ "$key" -gt $count ] || at=$key ;;
        space)
            if [ $kind = many ]; then
                name=$(name_at $at)
                if has "$answer" "$name"; then
                    answer=$(without "$answer" "$name")
                else
                    answer=$(with "$answer" "$name")
                fi
            fi
            ;;
        all)
            if [ $kind = many ]; then
                answer=$(printf '%s\n' "$items" | cut -d'|' -f1 | tr '\n' ' ')
                answer=${answer% }
            fi
            ;;
        enter)
            [ $kind = many ] || answer=$(name_at $at)
            if [ -n "$answer" ] || [ "${needs_one:-no}" = no ]; then break; fi
            hint="Select at least one with the space key."
            ;;
        leave | lost)
            if [ -n "$otherwise" ]; then
                answer=$otherwise
                break
            fi
            printf '%s[%sA\r%s[J' "$escape" $drawn "$escape"
            end_raw
            head_line "$done" "$dim" "$title"
            end "Canceled. No changes were made."
            exit 130
            ;;
        esac
    done
    printf '%s[%sA\r%s[J' "$escape" $drawn "$escape"
    end_raw
    head_line "$done" "$dim" "$title"
    chosen=
    while IFS='|' read -r name shown more; do
        ! has "$answer" "$name" || chosen="$chosen, $shown"
    done <<EOF
$items
EOF
    chosen=${chosen#, }
    line "$dim${chosen:-None}$off"
    gap
}

name_at() { printf '%s\n' "$items" | sed -n "$1p" | cut -d'|' -f1; }

# In one go over what was there, so that nothing flickers.
draw_choice() {
    out=$(
        [ $drawn = 0 ] || printf '%s[%sA\r' "$escape" $drawn
        printf '%s%s%s  %s%s%s%s\n' "$bright" "$now" "$off" "$bold" "$title" "$off" "$clear"
        number=0
        while IFS='|' read -r name shown more; do
            number=$((number + 1))
            if [ $kind = many ]; then
                sign="$dim$empty$off"
                ! has "$answer" "$name" || sign="$green$on$off"
            else
                sign="$dim$other$off"
                [ $number != $at ] || sign="$green$picked$off"
            fi
            pad=$(printf '%*s' $((wide - ${#shown})) '')
            look=$off more_look=$dim
            [ $number != $at ] || look=$bright more_look=$off
            printf '%s%s%s  %s %s%s%s%s  %s%s%s%s\n' "$dim" "$rail" "$off" "$sign" \
                "$look" "$shown" "$off" "$pad" "$more_look" "$more" "$off" "$clear"
        done <<EOF
$items
EOF
        if [ -n "$hint" ]; then
            foot="$yellow$hint$off"
        elif [ $kind = many ]; then
            foot="$dim$keys_shown move $dot space select $dot enter confirm $dot q quit$off"
        else
            foot="$dim$keys_shown move $dot enter select $dot q quit$off"
        fi
        printf '%s%s%s  %s%s\n' "$dim" "$last" "$off" "$foot" "$clear"
    )
    printf '%s\n' "$out"
    drawn=$((count + 2))
}

# A folder, typed with all the terminal has for that. Enter keeps the one that is shown.
ask_folder() { # title, folder, what checks it
    folder=$2
    while :; do
        head_line "$now" "$bright" "$1"
        line "${dim}Type a path, or press Enter for $off$(short "$folder")"
        printf '%s%s%s  ' "$dim" "$last" "$off"
        IFS= read -r typed <&3 || typed=
        printf '%s[3A\r%s[J' "$escape" "$escape"
        # shellcheck disable=SC2088
        case $typed in
        '') typed=$folder ;;
        '~') typed=$HOME ;;
        '~/'*) typed=$HOME/${typed#??} ;;
        esac
        while [ "$typed" != / ] && [ "$typed" != "${typed%/}" ]; do typed=${typed%/}; done
        why=$("$3" "$typed")
        if [ -z "$why" ]; then
            folder=$typed
            break
        fi
        careful "$(short "$typed"): $why"
    done
    head_line "$done" "$dim" "$1"
    line "$dim$(short "$folder")$off"
    gap
}

# Each says what is wrong with a folder, or nothing.
wrong_name() {
    case $1 in
    /*) ;;
    *)
        echo "enter an absolute path, starting with / or ~"
        return
        ;;
    esac
    case $1 in
    *[\"\$\`\\%\|\;:\&]* | *"$newline"* | *"$escape"*) echo "the path contains unsupported characters" ;;
    esac
}

wrong_home() {
    wrong=$(wrong_name "$1")
    if [ -n "$wrong" ]; then
        echo "$wrong"
    elif [ "$1" = "$root" ]; then
        :
    elif [ ${#1} -gt 60 ]; then
        echo "the path is too long (maximum 60 characters)"
    elif [ -e "$1" ] && [ ! -d "$1" ]; then
        echo "this is a file, not a folder"
    elif [ -d "$1" ] && [ -n "$(ls -A "$1" 2>/dev/null)" ]; then
        echo "the folder is not empty. Try $(short "${1%/}/goadr")"
    else
        can_make "$1"
    fi
}

wrong_bin() {
    wrong=$(wrong_name "$1")
    if [ -n "$wrong" ]; then
        echo "$wrong"
    elif [ -e "$1" ] && [ ! -d "$1" ]; then
        echo "this is a file, not a folder"
    else
        can_make "$1"
    fi
}

can_make() {
    above=$1
    while [ ! -e "$above" ]; do above=$(dirname "$above"); done
    if [ ! -d "$above" ] || [ ! -w "$above" ]; then echo "permission denied"; fi
}

# ---- This computer

look_around() {
    case $(uname -s) in
    Linux | Darwin | FreeBSD) ;;
    MINGW* | MSYS* | CYGWIN*) fail "For Windows, run in PowerShell:  irm $site/install.ps1 | iex" ;;
    *) fail "Unsupported operating system: $(uname -s)." ;;
    esac
    case $(uname -m) in
    x86_64 | amd64) arch=x86_64 ;;
    aarch64 | arm64) arch=aarch64 ;;
    *) fail "Unsupported architecture: $(uname -m). goadr runs on x86_64 and arm64." ;;
    esac
    # A shell that is translated for an Intel Mac says that it is on one.
    if [ $kernel = macos ] && [ "$(sysctl -n sysctl.proc_translated 2>/dev/null)" = 1 ]; then arch=aarch64; fi
    [ $kernel$arch != freebsdaarch64 ] || fail "goadr for FreeBSD runs on x86_64 only."
    tools_file=goadr-$kernel-$arch.tar.gz
    desktop_file=goadr-desktop-$kernel-$arch.tar.gz
    no_app_why=
    screen=
    desktop=
    distribution=
    if [ $kernel = linux ]; then
        look_at_linux
    elif [ $kernel = macos ]; then
        system="macOS $(sw_vers -productVersion)"
        [ -n "${SSH_CONNECTION:-}" ] || screen=Aqua
    else
        system="FreeBSD $(uname -r)"
    fi
}

# The command-line tool runs on any Linux. The desktop app needs more.
look_at_linux() {
    distribution=$( (. /etc/os-release && printf '%s' "$ID") 2>/dev/null) || distribution=
    libc=$(getconf GNU_LIBC_VERSION 2>/dev/null) || libc=
    libc=${libc#glibc }
    minor=${libc#*.}
    if [ "$distribution" = nixos ]; then
        no_app_why="desktop app: available as a Nix package"
    elif [ -z "$libc" ] && [ -e "/lib/ld-musl-$arch.so.1" ]; then
        desktop_file=goadr-desktop-$kernel-$arch-musl.tar.gz
    elif [ -z "$libc" ]; then
        no_app_why="desktop app requires glibc or musl"
    elif [ "${libc%%.*}" -lt 2 ] || { [ "${libc%%.*}" = 2 ] && [ "${minor%%.*}" -lt 28 ]; }; then
        no_app_why="desktop app requires glibc 2.28, found $libc"
    fi
    system=$( (. /etc/os-release && printf '%s' "${PRETTY_NAME:-$NAME}") 2>/dev/null) || system=Linux
    [ -z "${WAYLAND_DISPLAY:-}" ] || screen=Wayland
    [ -n "$screen" ] || [ -z "${DISPLAY:-}" ] || screen=X11
    desktop=$(printf '%s' "${XDG_CURRENT_DESKTOP:-}" | cut -d: -f1 | tr -cd 'A-Za-z0-9 _-')
}

look_for_goadr() {
    if [ -L "$root" ]; then
        home=$(cd "$root" 2>/dev/null && pwd -P) || home=
    elif [ -d "$root" ]; then
        home=$root
    fi
    [ -n "$home" ] || return 0
    [ ! -x "$home/bin/goadr" ] || is_there=yes
    was=$(remembered version)
    old_bin=$(remembered bin)
    [ -z "$old_bin" ] || bin=$old_bin
    had=$(remembered extras)
}

# One line of the file "install". It is only read, never run.
remembered() { # name
    [ ! -f "$home/install" ] || sed -n "s/^$1 //p" "$home/install" | head -1
}

find_shell() {
    shell=${SHELL:-}
    shell=${shell##*/}
    path_file=$(remembered path)
    [ -z "$path_file" ] || return 0
    case $shell in
    bash)
        path_file=$HOME/.bashrc
        # Terminals on a Mac start login shells, which read another file.
        [ $kernel != macos ] || path_file=$HOME/.bash_profile
        ;;
    zsh) path_file=${ZDOTDIR:-$HOME}/.zshrc ;;
    fish) path_file=${XDG_CONFIG_HOME:-$HOME/.config}/fish/conf.d/goadr.fish ;;
    esac
}

is_on_path() {
    case ":$PATH:" in *":$bin:"*) return 0 ;; esac
    return 1
}

path_line() {
    case $path_file in
    *.fish) printf 'fish_add_path "%s" # goadr' "$bin" ;;
    *) printf 'export PATH="%s:$PATH" # goadr' "$bin" ;;
    esac
}

read_release() {
    for tool in tar gzip; do
        command -v $tool >/dev/null 2>&1 || fail "$tool is required. Install it and run the installer again."
    done
    checksum "$0" >/dev/null 2>&1 || checksum /bin/sh >/dev/null 2>&1 || fail "sha256sum is required. Install it and run the installer again."
    if ! command -v curl >/dev/null 2>&1 && ! command -v wget >/dev/null 2>&1; then
        fail "curl or wget is required."
    fi
    work=$(mktemp -d)
    get SHA256SUMS "$work/SHA256SUMS" 2>"$work/why" ||
        fail "Could not download goadr $version. $(head -1 "$work/why")"
    if [ -z "$no_app_why" ] && [ "$(size_of $desktop_file)" = 0 ]; then
        no_app_why="desktop app is not available for $arch yet"
    fi
}

checksum() { # file
    if command -v sha256sum >/dev/null 2>&1; then
        sha256sum "$1" | cut -d' ' -f1
    elif command -v shasum >/dev/null 2>&1; then
        shasum -a 256 "$1" | cut -d' ' -f1
    else
        sha256 -q "$1"
    fi
}

size_of() { # name
    size=$(sed -n "s/^# \([0-9]*\) $1\$/\1/p" "$work/SHA256SUMS")
    printf '%s' "${size:-0}"
}

# What a standard installation has here, or what was chosen before.
set_defaults() {
    home=${home:-$root}
    if [ $is_there = yes ]; then
        extras=$had
        return
    fi
    extras=
    [ -z "$screen" ] || [ -n "$no_app_why" ] || extras="app entry"
    if ! is_on_path && [ -n "$path_file" ]; then extras=$(with "$extras" path); fi
}

# ---- What will be done

row() { # name, value, more about it
    line "$dim$1$off$(printf '%*s' $((20 - ${#1})) '')$2${3:+  $dim$3$off}"
}

yes_or_no() { if has "$extras" "$1"; then printf Yes; else printf No; fi; }

components() {
    if has "$extras" app; then printf 'Desktop app, command-line tool'; else printf 'Command-line tool'; fi
}

show_summary() {
    seen="${desktop:+$desktop${screen:+, }}$screen"
    row "System" "$system, $(uname -m)" "$seen"
    row "Version" "$version" "$(if [ $is_there = yes ] && [ -n "$was" ] && [ "$was" != "$version" ]; then printf 'installed: %s' "$was"; fi)"
    more=
    if has "$extras" app; then
        :
    elif [ -n "$no_app_why" ]; then
        more=$no_app_why
    elif [ $is_there = no ] && [ -z "$screen" ]; then
        more="no display detected"
    fi
    row "Components" "$(components)" "$more"
    row "Install location" "$(short "$home")"
    row "Command location" "$(short "$bin")/goadr"
    if [ $kernel = macos ]; then
        ! has "$extras" app || row "Application" "$(short "$mac_app")"
    else
        ! has "$extras" app || row "Launcher entry" "$(yes_or_no entry)"
    fi
    if has "$extras" path; then
        row "Modify PATH" "Yes" "$(short "$path_file")"
    elif is_on_path; then
        row "Modify PATH" "No" "already on your PATH"
    else
        row "Modify PATH" "No"
    fi
    total=$(size_of $tools_file)
    ! has "$extras" app || total=$((total + $(size_of $desktop_file)))
    row "Download size" "$(megabytes "$total")"
}

show_files() {
    file "$home/bin" "Programs"
    file "$home/core" "Sessions, history and settings"
    file "$home/install" "Installation record"
    file "$bin/goadr" "Command (symlink)"
    if [ $kernel = macos ]; then
        ! has "$extras" app || file "$mac_app" "Desktop app"
    elif has "$extras" app && has "$extras" entry; then
        file "$entry" "Launcher entry"
        file "$icon" "Icon"
    fi
    [ "$home" = "$root" ] || file "$root" "Symlink to the install location"
    ! has "$extras" path || file "$path_file" "One line added for PATH"
}

file() { # path, what it is
    shown=$(short "$1")
    pad=
    [ ${#shown} -ge 42 ] || pad=$(printf '%*s' $((42 - ${#shown})) '')
    line "$shown$pad  $dim$2$off"
}

ask_everything() {
    if [ $is_there = yes ]; then
        head_line "$done" "$dim" "goadr ${was} is installed in $(short "$home")"
        gap
        update="Update to $version"
        [ "$was" != "$version" ] || update="Reinstall $version"
        choose one "What would you like to do?" "update|$update|Your sessions, history and settings are kept
change|Modify installation|Components, command location, launcher, PATH
list|Show installed files|
remove|Uninstall|
cancel|Cancel|" update
        does=$answer
        case $does in
        update)
            does=install
            return
            ;;
        cancel) cancel ;;
        change)
            does=install
            customize
            ;;
        *) return ;;
        esac
    fi
    begin_page
    while :; do
        [ -z "$page" ] || printf '%s8%s[J' "$escape" "$escape"
        head_line "$now" "$bright" "Installation summary"
        show_summary
        gap
        choose one "Proceed with installation?" "go|Proceed|
custom|Customize|Location, components, launcher, PATH
files|Show files and folders|Everything that will be created or changed
cancel|Cancel|" go
        case $answer in
        go) return ;;
        custom)
            next_page
            customize
            ;;
        files)
            next_page
            head_line "$now" "$bright" "Files and folders"
            show_files
            gap
            line "${dim}Installed for $(id -un) only. sudo is not required.$off"
            line "${dim}Source: ${from#https://}$off"
            gap
            choose one "Continue" "back|Back to the summary|" back
            ;;
        cancel) cancel ;;
        esac
    done
}

# A page starts below the icon. What comes next replaces it, as long as it all fits.
begin_page() {
    page=
    [ "$lines" -ge 34 ] || return 0
    page=yes
    # Room for a whole page, so that the place does not move while it is filled.
    count=26
    while [ $count -gt 0 ]; do say; count=$((count - 1)); done
    printf '%s[26A\r%s7' "$escape" "$escape"
}

next_page() { [ -z "$page" ] || printf '%s8%s[J' "$escape" "$escape"; }

cancel() {
    end "Installation canceled. No changes were made."
    exit 130
}

customize() {
    if [ $is_there = no ]; then
        ask_folder "Install location" "$home" wrong_home
        home=$folder
    fi
    ask_folder "Command location" "$bin" wrong_bin
    bin=$folder

    answer=tools
    ! has "$extras" app || answer=app
    [ -n "$no_app_why" ] || choose one "Components" "app|Desktop app and command-line tool|$(megabytes $(($(size_of $tools_file) + $(size_of $desktop_file))))
tools|Command-line tool only|$(megabytes "$(size_of $tools_file)"), for servers and SSH" $answer
    if [ "$answer" = app ]; then
        has "$extras" app || extras=$(with "$extras" "app entry")
    else
        extras=$(without "$(without "$extras" app)" entry)
    fi

    choices=
    ! has "$extras" app || [ $kernel = macos ] || choices="entry|Add goadr to the application launcher|$(short "$entry")$newline"
    if [ -n "$path_file" ] && { has "$extras" path || ! is_on_path; }; then
        choices="${choices}path|Add $(short "$bin") to PATH|$(short "$path_file")$newline"
    else
        extras=$(without "$extras" path)
    fi
    if [ -n "$choices" ]; then
        kept_app=no
        ! has "$extras" app || kept_app=yes
        choose many "Additional options" "${choices%"$newline"}" "$(without "$extras" app)"
        extras=$answer
        [ $kept_app = no ] || extras=$(with "$extras" app)
    fi
}

# ---- Doing it

fail() {
    end_raw
    is_told=yes
    printf '%serror:%s %s\n' "$red" "$off" "$1" >&2
    [ -n "${has_changed:-}" ] || printf 'No changes were made.\n' >&2
    exit 1
}

leave() {
    code=$?
    trap - EXIT
    end_raw
    [ -z "$child" ] || kill "$child" 2>/dev/null || true
    if [ $code != 0 ] && [ -n "${has_changed:-}" ] && [ -z "${is_told:-}" ]; then
        printf '%serror:%s The installation did not complete. Your data was not touched.\n' "$red" "$off" >&2
        printf 'Run the installer again to finish it.\n' >&2
    fi
    # Made by mktemp, and by nobody else.
    [ -z "$work" ] || rm -rf "${work:?}"
    printf '%s%s' "$wrap" "$show"
    exit $code
}

# GitHub sometimes says for a moment that a file isn't there.
get() { # name, where to
    for pause in 1 3 0; do
        if get_once "$1" "$2" 2>"$work/tried"; then return 0; fi
        [ $pause = 0 ] || sleep $pause
    done
    cat "$work/tried" >&2
    return 1
}

get_once() { # name, where to
    if command -v curl >/dev/null 2>&1; then
        curl -fsSL --retry 3 --connect-timeout 20 -o "$2" "$from/$1"
    else
        wget -q -O "$2" "$from/$1"
    fi
}

megabytes() { printf '%s.%s MB' $(($1 / 1000000)) $(($1 / 100000 % 10)); }

# The checksums also say how large each file is, in lines like "# 1234 name".
fetch() { # name, what it is
    size=$(size_of "$1")
    get "$1" "$work/$1" 2>"$work/why" &
    child=$!
    if [ "$looks" = yes ]; then
        printf '%s%s' "$hide" "$nowrap"
        while kill -0 $child 2>/dev/null; do
            show_progress "$2" "$1"
            sleep 0.1
        done
        printf '\r%s%s%s' "$clear" "$wrap" "$show"
    fi
    if ! wait $child; then
        child=
        fail "Download failed: $1. $(head -1 "$work/why")"
    fi
    child=
    wanted=$(sed -n "s/^\([0-9a-f]*\) [ *]$1\$/\1/p" "$work/SHA256SUMS")
    [ -n "$wanted" ] || fail "$1 is not part of goadr $version."
    [ "$(checksum "$work/$1")" = "$wanted" ] ||
        fail "Checksum mismatch: $1. The download is incomplete or was altered."
    good "Downloaded $2  $dim$(megabytes "$(wc -c <"$work/$1")"), checksum verified$off"
}

show_progress() { # what it is, name
    have=0
    [ ! -f "$work/$2" ] || have=$(wc -c <"$work/$2")
    have=$((have))
    if [ "$size" = 0 ]; then
        printf '\r%s%s%s  Downloading %s  %s%s%s%s' "$dim" "$rail" "$off" "$1" "$dim" "$(megabytes $have)" "$off" "$clear"
        return
    fi
    length=28 filled=$((have * 28 / size)) bar='' left=''
    [ $filled -le $length ] || filled=$length
    while [ $length -gt $filled ]; do left=$left$rest length=$((length - 1)); done
    while [ $length -gt 0 ]; do bar=$bar$full length=$((length - 1)); done
    printf '\r%s%s%s  Downloading %s  %s%s%s%s%s  %s%s / %s%s%s' "$dim" "$rail" "$off" "$1" "$bright" "$bar" "$off$dim" "$left" "$off" \
        "$dim" "$(megabytes $have)" "$(megabytes "$size")" "$off" "$clear"
}

# A program that runs can't be written over, but its name can go to another file.
put() { # file, goal, mode
    cp "$1" "$2.new"
    chmod "$3" "$2.new"
    mv -f "$2.new" "$2"
}

is_ours() { # path
    [ -L "$1" ] || return 1
    case $(readlink "$1") in "$home/bin/"* | "$root/bin/"*) return 0 ;; esac
    return 1
}

unlink_ours() { ! is_ours "$1" || rm -f "$1"; }

install_all() {
    head_line "$now" "$bright" "Installing goadr $version"
    # Everything is here and whole before anything is changed.
    fetch $tools_file "goadr"
    ! has "$extras" app || fetch $desktop_file "desktop app"
    tar -xzf "$work/$tools_file" -C "$work"
    ! has "$extras" app || tar -xzf "$work/$desktop_file" -C "$work"

    for name in goadr/goadr goadr/goadr-core goadr/goadr-holder; do
        [ -f "$work/$name" ] || fail "The package is incomplete: $name is missing."
    done
    if has "$extras" app; then
        parts="goadr-app goadr.png goadr.desktop"
        [ $kernel != macos ] || parts=goadr.app/Contents/MacOS/goadr-app
        for name in $parts; do
            [ -f "$work/goadr-desktop/$name" ] || fail "The package is incomplete: $name is missing."
        done
    fi

    has_changed=yes
    (umask 077 && mkdir -p "$home")
    [ "$home" = "$root" ] || [ -L "$root" ] || ln -s "$home" "$root"
    mkdir -p "$home/bin" "$bin"
    for program in goadr-holder goadr-core goadr; do
        put "$work/goadr/$program" "$home/bin/$program" 755
    done
    for text in LICENSE THIRD_PARTY.txt; do
        [ ! -f "$work/goadr/$text" ] || put "$work/goadr/$text" "$home/bin/$text" 644
    done
    if has "$extras" app; then install_app; else remove_app; fi
    good "Installed to $(short "$home")"

    [ -z "$old_bin" ] || [ "$old_bin" = "$bin" ] || unlink_ours "$old_bin/goadr"
    if { [ -e "$bin/goadr" ] || [ -L "$bin/goadr" ]; } && ! is_ours "$bin/goadr"; then
        careful "$(short "$bin/goadr") already exists and was not replaced. Use $(short "$home/bin/goadr")"
    else
        ln -sfn "$home/bin/goadr" "$bin/goadr"
        good "Created command $(short "$bin/goadr")"
    fi
    if has "$extras" path; then add_path; else remove_path; fi
    remember
    replace_running
    has_changed=
    gap
}

remember() {
    {
        say "version $version"
        say "bin $bin"
        say "extras $extras"
        ! has "$extras" path || say "path $path_file"
    } >"$home/install.new"
    mv -f "$home/install.new" "$home/install"
}

# How this distribution installs what the desktop app needs.
library_packages() {
    family=$( (. /etc/os-release && printf '%s %s' "$ID" "${ID_LIKE:-}") 2>/dev/null) || family=
    for name in $family; do
        case $name in
        debian | ubuntu) echo "apt install libfontconfig1 libfreetype6 libxcb1 libxkbcommon0 libxkbcommon-x11-0 libwayland-client0 libvulkan1 mesa-vulkan-drivers" ;;
        arch) echo "pacman -S --needed fontconfig freetype2 libxcb libxkbcommon libxkbcommon-x11 wayland vulkan-icd-loader" ;;
        fedora | rhel) echo "dnf install fontconfig freetype libxcb libxkbcommon libxkbcommon-x11 libwayland-client vulkan-loader mesa-vulkan-drivers" ;;
        suse | opensuse) echo "zypper install fontconfig libfreetype6 libxcb1 libxkbcommon0 libxkbcommon-x11-0 libwayland-client0 libvulkan1" ;;
        alpine) echo "apk add fontconfig freetype libxcb libxkbcommon libxkbcommon-x11 wayland-libs-client vulkan-loader mesa-vulkan-swrast font-dejavu" ;;
        void) echo "xbps-install -S fontconfig freetype libxcb libxkbcommon libxkbcommon-x11 wayland vulkan-loader" ;;
        *) continue ;;
        esac
        return
    done
}

# On a Mac an app is a folder, and the window looks for the core beside itself.
install_mac_app() {
    unlink_mac_app
    [ ! -e "$mac_app" ] || fail "$(short "$mac_app") already exists and was not installed by this installer. Move it away first."
    mkdir -p "${mac_app%/*}"
    mv "$work/goadr-desktop/goadr.app" "$mac_app"
    for program in goadr-core goadr-holder; do
        ln -s "$home/bin/$program" "$mac_app/Contents/MacOS/$program"
    done
    printf '#!/bin/sh\nexec open "%s"\n' "$mac_app" >"$work/goadr-app"
    put "$work/goadr-app" "$home/bin/goadr-app" 755
    good "Added goadr to $(short "${mac_app%/*}")"
}

unlink_mac_app() {
    if [ "$(readlink "$mac_app/Contents/MacOS/goadr-core")" = "$home/bin/goadr-core" ]; then rm -rf "${mac_app:?}"; fi
}

install_app() {
    if [ $kernel = macos ]; then
        install_mac_app
        return
    fi
    put "$work/goadr-desktop/goadr-app" "$home/bin/goadr-app" 755
    if has "$extras" entry; then
        mkdir -p "${entry%/*}" "${icon%/*}"
        put "$work/goadr-desktop/goadr.png" "$icon" 644
        # The launcher may not know where the command is.
        sed "s|^Exec=.*|Exec=\"$home/bin/goadr-app\"|" "$work/goadr-desktop/goadr.desktop" >"$entry"
        good "Added goadr to the application launcher"
    else
        remove_entry
    fi
    missing=$(ldd "$home/bin/goadr-app" 2>&1 | sed -n -e 's/^[[:space:]]*\([^ ]*\) => not found.*/\1/p' -e 's/^Error loading shared library \([^:]*\):.*/\1/p' | tr '\n' ' ')
    if [ -n "$missing" ]; then
        careful "Missing libraries: $missing"
        libraries=$(library_packages)
        [ -z "$libraries" ] || line "To install them, run:  sudo $libraries"
    fi
}

# The new core takes over all sessions from the one that runs; none of them ends.
replace_running() {
    real=$(cd "$home" && pwd -P)
    if [ -n "$(running goadr-core)" ]; then
        (cd / && exec "$home/bin/goadr-core" --take-over "$home/core" </dev/null >/dev/null 2>&1 &)
        good "Restarted the background service. Running sessions were not interrupted"
        [ -z "$(running goadr-app)" ] || line "Close and reopen the goadr window to finish the update."
    fi
}

# What runs from our folder, also if its file was replaced meanwhile.
running() { # start of the name
    if [ ! -r /proc/self/exe ]; then
        # What the app on a Mac starts runs from the folder of the app.
        for program in "$real/bin/$1" "$mac_app/Contents/MacOS/$1"; do
            pgrep -f "^$(printf '%s' "$program" | sed 's/[][\\.*^$+?(){}|]/\\&/g')" | tr '\n' ' ' || true
        done
        return
    fi
    for process in /proc/[0-9]*; do
        case $(readlink "$process/exe" 2>/dev/null) in
        "$real/bin/$1"*) printf '%s ' "${process#/proc/}" ;;
        esac
    done
}

add_path() {
    mkdir -p "${path_file%/*}"
    if [ -f "$path_file" ] && grep -qxF "$(path_line)" "$path_file"; then return; fi
    remove_path
    if [ -s "$path_file" ] && [ -n "$(tail -c1 "$path_file")" ]; then say >>"$path_file"; fi
    say "$(path_line)" >>"$path_file"
    good "Added $(short "$bin") to PATH in $(short "$path_file")"
}

# Only lines that end in our name go, and only in the file we wrote to.
remove_path() {
    file=$(remembered path)
    if [ -z "$file" ] || [ ! -f "$file" ]; then return 0; fi
    grep -v ' # goadr$' "$file" >"$home/path.new" || true
    # Written into the same file, which may be a link into somebody's dotfiles.
    cat "$home/path.new" >"$file"
    rm -f "$home/path.new"
    case $file in */conf.d/goadr.fish) [ -s "$file" ] || rm -f "$file" ;; esac
}

finish() {
    if [ $is_there = yes ]; then
        head_line "$done" "$green" "goadr $version is ready"
    else
        head_line "$done" "$green" "goadr was installed successfully"
    fi
    gap
    if is_on_path; then
        line "Get started:   ${bold}goadr$off"
    else
        if has "$extras" path; then
            line "To get started, restart your terminal or run:"
        else
            line "$(short "$bin") is not on your PATH. To use goadr, run:"
        fi
        gap
        line "  export PATH=\"$bin:\$PATH\""
        line "  ${bold}goadr$off"
    fi
    if [ "$distribution" = nixos ]; then
        gap
        line "Desktop app:   ${bold}nix run github:goadrdev/releases$off"
    fi
    gap
    line "${dim}Update:        run this installer again$off"
    line "${dim}Uninstall:     curl -fsSL $site/install.sh | sh -s -- --uninstall$off"
    end "${dim}Learn more:    $site$off"
}

# ---- Listing and removing

show_list() {
    if [ $is_there = no ]; then
        say "goadr is not installed."
        return
    fi
    extras=$had
    head_line "$first" "$dim" "goadr $was"
    show_files
    end "${dim}Total size: $(du -sh "$home/" 2>/dev/null | cut -f1)$off"
}

remove_entry() {
    if grep -qsF "$home/bin/" "$entry"; then rm -f "$entry" "$icon"; fi
}

remove_app() {
    [ $kernel != macos ] || unlink_mac_app
    remove_entry
    rm -f "$home/bin/goadr-app"
}

remove() {
    if [ $is_there = no ]; then
        say "goadr is not installed."
        return
    fi
    everything=no
    real=$(cd "$home" && pwd -P)
    if [ $asks = yes ]; then
        choose one "Uninstall goadr $was?" "keep|Uninstall, keep my data|Sessions, history and settings stay in $(short "$home")
all|Uninstall and delete all data|$(du -sh "$home/" 2>/dev/null | cut -f1) in $(short "$home")
cancel|Cancel|" keep
        case $answer in
        cancel) cancel_removal ;;
        all)
            choose one "This stops all running sessions and permanently deletes your data. Continue?" "no|No|
yes|Yes, delete everything|" no
            [ "$answer" = yes ] || cancel_removal
            everything=yes
            ;;
        esac
    fi
    # A window without its program could only fail. The sessions don't belong to it.
    end_all goadr-app
    [ $everything = no ] || end_all goadr
    unlink_ours "$bin/goadr"
    remove_app
    remove_path
    for name in goadr goadr-core goadr-holder LICENSE THIRD_PARTY.txt; do rm -f "$home/bin/$name"; done
    rm -f "$home/install"
    rmdir "$home/bin" 2>/dev/null || true
    head_line "$done" "$green" "goadr was uninstalled"
    if [ $everything = no ]; then
        [ -z "$(running goadr-)" ] || line "Sessions that are still running continue until you end them."
        end "Your data is still in $(short "$home"). Installing goadr again picks it up."
        return
    fi
    # Only what goadr has made. Whatever else somebody put there stays.
    rm -rf "${real:?}/core"
    if rmdir "$real" 2>/dev/null; then
        [ ! -L "$root" ] || rm -f "$root"
        end "All data was deleted."
    else
        end "$(short "$real") was kept because it contains files that are not from goadr."
    fi
}

cancel_removal() {
    end "Uninstall canceled. No changes were made."
    exit 130
}

end_all() { # start of the name
    for how in TERM KILL; do
        found=$(running "$1")
        [ -n "$found" ] || return 0
        # shellcheck disable=SC2086
        kill -s $how $found 2>/dev/null || true
        sleep 0.5
    done
}

# What was given in the line, for when nothing is asked.
take_options() {
    if [ -n "$given_bin" ]; then
        wrong=$(wrong_bin "$given_bin")
        [ -z "$wrong" ] || fail "Invalid command location $given_bin: $wrong"
        if [ "$given_bin" != "$bin" ]; then
            bin=$given_bin
            extras=$(without "$extras" path)
            if ! is_on_path && [ -n "$path_file" ]; then extras=$(with "$extras" path); fi
        fi
    fi
    if [ -n "$given_home" ] && [ "$given_home" != "$home" ]; then
        [ $is_there = no ] || fail "goadr is already installed in $home. Uninstall it first to use another location."
        wrong=$(wrong_home "$given_home")
        [ -z "$wrong" ] || fail "Invalid install location $given_home: $wrong"
        home=$given_home
    fi
    if [ -n "$no_app_why" ]; then no_app=yes; fi
    [ -z "$no_app" ] || extras=$(without "$(without "$extras" app)" entry)
    [ -z "$no_entry" ] || extras=$(without "$extras" entry)
    [ -z "$no_path" ] || extras=$(without "$extras" path)
}

main() {
    looks=no
    if [ -t 1 ] && [ "${TERM:-dumb}" != dumb ]; then looks=yes; fi
    set_style
    trap leave EXIT
    trap 'exit 130' HUP INT TERM
    given_home=${GOADR_INSTALL_DIR:-} given_bin=${GOADR_BIN_DIR:-} no_path=${GOADR_NO_MODIFY_PATH:-}
    no_app='' no_entry=''
    while [ $# -gt 0 ]; do
        case $1 in
        --yes | -y) asks=no ;;
        --install-dir | --bin-dir | --version)
            [ $# -gt 1 ] || fail "$1 requires a value."
            case $1 in
            --install-dir) given_home=$2 ;;
            --bin-dir) given_bin=$2 ;;
            *)
                version=v${2#v}
                from=${GOADR_FROM:-https://github.com/goadrdev/releases/releases/download/$version}
                ;;
            esac
            shift
            ;;
        --no-desktop) no_app=yes ;;
        --no-desktop-entry) no_entry=yes ;;
        --no-modify-path) no_path=yes ;;
        --dry-run) does=plan asks=no ;;
        --list) does=list asks=no ;;
        --uninstall) does=remove ;;
        --help | -h)
            usage
            return
            ;;
        *) fail "Unknown option: $1. Run with --help to see all options." ;;
        esac
        shift
    done
    given_home=${given_home%/} given_bin=${given_bin%/}

    # Beside the files of a release, those are taken.
    if [ -z "${GOADR_FROM:-}" ] && [ "${0##*/}" = install.sh ] && [ -f SHA256SUMS ]; then
        from=file://$(pwd)
    fi
    if [ $looks = no ] || ! (exec 3</dev/tty) 2>/dev/null; then asks=no; fi
    columns=80 lines=40
    if [ $asks = yes ]; then
        open_keys
        columns=$(stty size <&3)
        lines=${columns% *} columns=${columns#* }
    fi

    look_for_goadr
    find_shell
    if [ $does = install ] || [ $does = plan ]; then
        look_around
        read_release
        set_defaults
        take_options
    fi
    if [ $asks = yes ]; then
        banner
        [ $does != install ] || ask_everything
    fi
    case $does in
    install)
        install_all
        finish
        ;;
    plan)
        head_line "$first" "$dim" "Installation summary"
        show_summary
        gap
        line "${bold}Files and folders$off"
        show_files
        end "Dry run. No changes were made."
        ;;
    list) show_list ;;
    remove) remove ;;
    esac
}

# The icon: a to x are the 24 greys of a terminal, a dot is nothing.
art='...fffffffffffffffffffe...
..ffffffffffffgijkkkjihf..
.fffffffffffilmnlmlllmmki.
fffffffffehmonmprkkklllmmm
ffffffffejoonnmmuxtpmlmmnn
fffffffejponnnnmlqwxwnmnno
ffffffeionoponnnnkkvxrhono
ffffkegnoolgdbcehlqwxrcoop
ffefrfhkjfaabntuuwxxwfcppq
eefersjhdabaoxxxwusndakppq
eefeiuvoabaanxoedbaaemppqr
eeeedlrdaabaakiaaabejmprqr
eeeeekjablgaaaabaaaaabelst
eeeeeicaijaaabaaaaaaabaagr
eeeeebabbaaaaaaaaaaaaabbad
eeeebaaaaaaaaabaaaaaaaabbb
eeebaaaaaaaaabaaaaaaaaabbb
eeedaaaaaaaaaaaaaaaaaaaabb
eeeebaabdddaaaaaaaaaaaaabb
eeeeeddeedfhaaaabaaaaaaabb
ddeddeedddekdabbaaaaaaaabb
ddddddddedfkfacaaaaaaaabbb
ddddddddddhkgbbaaaaaaaaabb
.ddddddddfjjdbaaaaaaaaaaa.
..ddddddfjkeabaaaaaaaaaa..
...ddddhkkibbaaaaaaaaaa...'

# The last line, so that half a download does nothing.
main "$@"
