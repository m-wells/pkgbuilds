#!/bin/bash
set -euo pipefail
PKG_FILE="$1"

# Check that the package's k3s is upstream's own binary (unstripped, so its
# checksum is the one the PKGBUILD pins) and runs, and that the unit and its
# environment file are in place. The package is not installed: nothing here
# needs it to be, and k3s is not started.
echo "Testing k3s-stable-bin..."

fail() {
    echo "Error: $*"
    exit 1
}

pkgdir=$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)
work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT
bsdtar -xf "$PKG_FILE" -C "$work"
pkgver=$(sed -n 's/^pkgver = \(.*\)-[^-]*$/\1/p' "$work/.PKGINFO")

pin=$(sed -n "s/^sha256sums=('\([0-9a-f]\{64\}\)'.*/\1/p" "$pkgdir/PKGBUILD")
[[ "$pin" =~ ^[0-9a-f]{64}$ ]] || fail "could not read the binary's pin from the PKGBUILD"
sum=$(sha256sum "$work/usr/bin/k3s")
[ "${sum%% *}" = "$pin" ] || fail "/usr/bin/k3s is not upstream's binary (stripped?): ${sum%% *}, pinned $pin"
echo "/usr/bin/k3s is upstream's binary ($pin)"

version=$("$work/usr/bin/k3s" --version)
echo "$version"
grep -qF "k3s version v${pkgver} " <<< "$version" || fail "k3s does not report v${pkgver}"

unit="$work/usr/lib/systemd/system/k3s.service"
env="$work/etc/systemd/system/k3s.service.env"
[ -f "$unit" ] || fail "no k3s.service"
grep -qx 'EnvironmentFile=/etc/systemd/system/k3s.service.env' "$unit" || fail "k3s.service does not read k3s.service.env"
grep -qx 'ExecStart=/usr/bin/k3s server' "$unit" || fail "k3s.service does not start /usr/bin/k3s server"
[ -f "$env" ] || fail "no k3s.service.env"
mode=$(bsdtar -tvf "$PKG_FILE" etc/systemd/system/k3s.service.env | awk '{print $1}')
[ "$mode" = "-r--------" ] || fail "k3s.service.env is $mode, not -r--------"
grep -qx 'backup = etc/systemd/system/k3s.service.env' "$work/.PKGINFO" || fail "k3s.service.env is not in backup"
echo "unit and environment file in place"
