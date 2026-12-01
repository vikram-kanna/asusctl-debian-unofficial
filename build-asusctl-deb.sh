#!/usr/bin/env bash
# Build an unofficial Debian .deb from the official ASUSCTL source repository.
# Tested packaging approach is best-effort: upstream does not officially support Debian.
set -Eeuo pipefail

REPO="https://github.com/OpenGamingCollective/asusctl.git"
REF="${ASUSCTL_REF:-main}"
WORKDIR="${ASUSCTL_WORKDIR:-$PWD/asusctl-debian-build}"
OUTDIR="${ASUSCTL_OUTDIR:-$PWD/dist}"
JOBS="${JOBS:-$(nproc)}"
PKGROOT="$WORKDIR/pkgroot"
SRC="$WORKDIR/src"

need_cmd() { command -v "$1" >/dev/null 2>&1 || { echo "Missing command: $1" >&2; exit 1; }; }

if [[ $EUID -eq 0 ]]; then
  SUDO=""
else
  SUDO="sudo"
fi

need_cmd git
need_cmd dpkg-deb
need_cmd apt-get

echo "==> Installing Debian build dependencies"
$SUDO apt-get update
$SUDO apt-get install -y \
  build-essential cmake clang libclang-dev pkg-config \
  libudev-dev libfontconfig-dev libxkbcommon-dev libssl-dev \
  libasound2-dev libfreetype6-dev libexpat1-dev \
  libxcb-composite0-dev libseat-dev libinput-dev libgbm-dev \
  libgtk-3-dev libpango1.0-dev libgdk-pixbuf-2.0-dev \
  libglib2.0-dev libdbus-1-dev libsystemd-dev \
  curl ca-certificates git dpkg-dev

echo "==> Installing Rust stable with rustup (if needed)"
if ! command -v cargo >/dev/null 2>&1; then
  curl --proto '=https' --tlsv1.2 -sSf https://sh.rustup.rs | sh -s -- -y --profile minimal
fi
# shellcheck disable=SC1091
source "$HOME/.cargo/env"
rustup toolchain install stable
rustup default stable
rustup component add rustfmt

echo "==> Fetching ASUSCTL: $REPO ($REF)"
mkdir -p "$WORKDIR" "$OUTDIR"
if [[ -d "$SRC/.git" ]]; then
  git -C "$SRC" fetch --tags origin
  git -C "$SRC" checkout "$REF"
  git -C "$SRC" pull --ff-only origin "$REF" 2>/dev/null || true
else
  rm -rf "$SRC"
  git clone --filter=blob:none "$REPO" "$SRC"
  git -C "$SRC" checkout "$REF"
fi

VERSION="$(git -C "$SRC" describe --tags --always 2>/dev/null | sed 's/[^A-Za-z0-9.+~:-]/./g')"
[[ -n "$VERSION" ]] || VERSION="0~git$(date +%Y%m%d)"
ARCH="$(dpkg --print-architecture)"
PKGVER="${VERSION//-/.}"
PKGVER="${PKGVER//+/.}"
PKGROOT="$WORKDIR/pkgroot"
rm -rf "$PKGROOT"
mkdir -p "$PKGROOT/DEBIAN"

echo "==> Building ASUSCTL"
cd "$SRC"
make -j"$JOBS"

echo "==> Staging installation into package root"
if ! make DESTDIR="$PKGROOT" install; then
  echo "ERROR: upstream 'make install' did not support DESTDIR or failed." >&2
  echo "No .deb was produced. See upstream Debian build guidance." >&2
  exit 1
fi

cat > "$PKGROOT/DEBIAN/control" <<EOF
Package: asusctl
Version: ${PKGVER}
Section: utils
Priority: optional
Architecture: ${ARCH}
Maintainer: Local Debian Builder
Depends: libc6, libudev1, libfontconfig1, libxkbcommon0, libssl3, libasound2, libfreetype6, libexpat1, libxcb1, libseat1, libinput10, libgbm1, libgtk-3-0, libpango-1.0-0, libgdk-pixbuf-2.0-0, libglib2.0-0
Description: ASUS laptop control daemon and tools
 Unofficial Debian package built locally from the OpenGamingCollective
 asusctl source repository. Debian is not an officially supported target.
EOF

cat > "$PKGROOT/DEBIAN/postinst" <<'EOF'
#!/bin/sh
set -e
if command -v systemctl >/dev/null 2>&1; then
  systemctl daemon-reload || true
  if [ -d /run/systemd/system ]; then
    systemctl enable asusd.service 2>/dev/null || true
    systemctl enable asus-shutdown.service 2>/dev/null || true
  fi
fi
exit 0
EOF
cat > "$PKGROOT/DEBIAN/prerm" <<'EOF'
#!/bin/sh
set -e
if command -v systemctl >/dev/null 2>&1 && [ -d /run/systemd/system ]; then
  systemctl disable --now asus-shutdown.service 2>/dev/null || true
  systemctl stop asusd.service 2>/dev/null || true
fi
exit 0
EOF
chmod 0755 "$PKGROOT/DEBIAN/postinst" "$PKGROOT/DEBIAN/prerm"

DEB="$OUTDIR/asusctl_${PKGVER}_${ARCH}.deb"
echo "==> Creating Debian package: $DEB"
dpkg-deb --root-owner-group --build "$PKGROOT" "$DEB"
echo
echo "Build complete."
echo "Install with: sudo apt install '$DEB'"
echo "Then check:   systemctl status asusd"
echo
echo "NOTE: This is an unofficial community-built package. Review the upstream"
echo "Debian support status and verify your kernel is >= 6.19 before relying on"
echo "hardware features. The script does not install kernel patches."
