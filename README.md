# ASUSCTL Debian Builder

A simple script to download ASUSCTL source and try to build a Debian `.deb` package.

## Requirements

- Debian 13
- Internet connection
- `sudo` access

## Run

Open a terminal in this folder and execute:

```bash
chmod +x build-asusctl-deb.sh
./build-asusctl-deb.sh
```

When the build finishes, the package should be in the `dist/` folder.

## Install

```bash
sudo apt install ./dist/asusctl_*.deb
```

## Check

```bash
systemctl status asusd
```
## Start asusd

```bash
systemctl start asusd
```

## Uninstall

```bash
sudo apt remove asusctl
```

## Source

https://github.com/OpenGamingCollective/asusctl

**Note:** This is an unofficial Debian build script. The build may need changes to work with the current ASUSCTL source or your Debian system. A successful build does not guarantee that your ASUS laptop is supported.
