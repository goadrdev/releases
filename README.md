# goadr releases

Downloads of [goadr](https://goadrdev.github.io), an app to run and steer coding agents on your own computer. It is an early preview.

## Install

Linux, macOS and FreeBSD:

```sh
curl -fsSL https://goadrdev.github.io/install.sh | sh
```

Windows, in PowerShell:

```powershell
irm https://goadrdev.github.io/install.ps1 | iex
```

NixOS, or any system with Nix and flakes:

```sh
nix run github:goadrdev/releases
```

The installer shows every location and option before it changes anything. It installs for your user only and never needs sudo or administrator rights. Run it again to update or uninstall.

Without prompts:

```sh
curl -fsSL https://goadrdev.github.io/install.sh | sh -s -- --yes
```

```powershell
& ([scriptblock]::Create((irm https://goadrdev.github.io/install.ps1))) -Yes
```

## Supported systems

| | Command-line tool | Desktop app |
| --- | --- | --- |
| Linux x86_64, arm64 | any distribution | glibc 2.28 or newer, Alpine, NixOS |
| macOS 12 or newer, Apple silicon and Intel | yes | yes |
| Windows 10 (1809) or newer, x86_64 | yes | yes |
| Windows 11, arm64 | yes, translated | yes, translated |
| FreeBSD x86_64 | yes | not yet |

Each release is installed, updated and removed on fresh machines by the [workflow](.github/workflows/try.yml) in this repository.

## Verify a download

`SHA256SUMS` in each release has the checksums; the installers check them for you.
