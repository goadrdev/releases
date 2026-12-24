# goadr releases

Downloads of [goadr](https://goadrdev.github.io), an app to run and steer coding agents on your own computer. It is an early preview.

## Install

Interactive, shows every location and option before it changes anything:

```sh
curl -fsSL https://goadrdev.github.io/install.sh | sh
```

Without prompts:

```sh
curl -fsSL https://goadrdev.github.io/install.sh | sh -s -- --yes
```

It installs for your user only, into `~/.goadr`, and never needs sudo. Run it again to update or uninstall. `--help` lists all options.

NixOS, or any system with Nix and flakes:

```sh
nix run github:goadrdev/releases
```

## Supported systems

| | Command-line tool | Desktop app |
| --- | --- | --- |
| Linux x86_64 | any distribution | glibc 2.35 or newer, NixOS |
| Linux arm64 | any distribution | not yet |
| Windows, macOS | not yet | not yet |

## Verify a download

`SHA256SUMS` in each release has the checksums; the installer checks them for you.
