#!/bin/bash
set -euo pipefail
PKG_FILE="$1"

# The package is DKMS source. Check that it carries the whole tree, then build
# every module its dkms.conf names, as dkms would, against each installed
# kernel's headers. The package is not installed: its pacman hook would run
# dkms against whatever kernels the build host has.
echo "Testing tuxedo-drivers-dkms..."

pkgver=$(bsdtar -xOf "$PKG_FILE" .PKGINFO | sed -n 's/^pkgver = \(.*\)-[^-]*$/\1/p')

# CI's container has no kernel headers. linux-lts is the homeserver's kernel;
# linux is Arch's newest, where a break would show first.
if ! compgen -G "/usr/lib/modules/*/build/Makefile" > /dev/null; then
    sudo pacman -S --noconfirm --needed linux-headers linux-lts-headers
fi

work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT
bsdtar -xf "$PKG_FILE" -C "$work" usr
src="$work/usr/src/tuxedo-drivers-${pkgver}"

fail() {
    echo "Error: $*"
    exit 1
}

[ -f "$src/dkms.conf" ] || fail "no dkms.conf in /usr/src/tuxedo-drivers-${pkgver}"
grep -qx "PACKAGE_VERSION=\"${pkgver}\"" "$src/dkms.conf" || fail "dkms.conf's PACKAGE_VERSION is not ${pkgver}"
grep -qx 'AUTOINSTALL="yes"' "$src/dkms.conf" || fail "dkms.conf does not set AUTOINSTALL"
for glob in 'usr/lib/udev/rules.d/*.rules' 'usr/lib/udev/hwdb.d/*.hwdb' 'usr/lib/modprobe.d/*.conf'; do
    n=$(compgen -G "$work/$glob" | wc -l || true)
    [ "$n" -gt 0 ] || fail "nothing at /$glob"
    echo "/$glob: $n"
done

# dkms reads dkms.conf as shell, and so does this check.
mapfile -t modules < <(
    # shellcheck source=/dev/null
    source "$src/dkms.conf"
    for i in "${!BUILT_MODULE_NAME[@]}"; do
        printf '%s/%s.ko\n' "${BUILT_MODULE_LOCATION[i]:-.}" "${BUILT_MODULE_NAME[i]}"
    done
)
[ "${#modules[@]}" -gt 0 ] || fail "dkms.conf names no modules"
echo "dkms.conf names ${#modules[@]} modules"

for makefile in /usr/lib/modules/*/build/Makefile; do
    kbuild=${makefile%/Makefile}
    build="$work/build-$(basename "$(dirname "$kbuild")")"
    cp -R "$src" "$build"
    echo "==> Building against $kbuild"
    make -C "$kbuild" M="$build" -j"$(nproc)" modules > "$build.log" 2>&1 || {
        tail -n 50 "$build.log"
        fail "module build failed against $kbuild"
    }
    for ko in "${modules[@]}"; do
        [ -f "$build/$ko" ] || fail "$ko was not built against $kbuild"
    done
    echo "all ${#modules[@]} modules built"
done
