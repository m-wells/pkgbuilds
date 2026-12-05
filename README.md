# pkgbuilds (personal)

[![Build packages](https://github.com/m-wells/pkgbuilds/actions/workflows/build.yml/badge.svg)](https://github.com/m-wells/pkgbuilds/actions/workflows/build.yml)
[![Check for Updates](https://github.com/m-wells/pkgbuilds/actions/workflows/watch.yml/badge.svg)](https://github.com/m-wells/pkgbuilds/actions/workflows/watch.yml)

Personal Arch Linux packages with automated builds and version tracking,
published as the `[markwells-dev]` pacman repository. These packages exist
to serve my own machines (see the homelab ansible roles that consume them);
they are not published to the AUR.

TwoWells **product** packages (catenary, lattice, themis) live in
[TwoWells/pkgbuilds](https://github.com/TwoWells/pkgbuilds), which publishes
the `[twowells]` repository and the AUR packages. The two repos split in
2026-08; this one inherited the `markwells-dev` name.

## Usage

```bash
# Import the maintainer's signing key (the copy CI trusts too), then trust it
# by full fingerprint
curl -fsSL https://raw.githubusercontent.com/m-wells/pkgbuilds/main/keys/markwells-dev.asc | sudo pacman-key --add -
sudo pacman-key --lsign-key 80C3DD9FF6294102C0A5FB5CED9FEE0BB96D6A5E

# Add to /etc/pacman.conf (before [core] for priority over official packages)
[markwells-dev]
SigLevel = Required
Server = https://github.com/m-wells/pkgbuilds/releases/latest/download

# Sync and install
sudo pacman -Sy
sudo pacman -S <package-name>
```

## Trust policy

See [PROVENANCE.md](PROVENANCE.md) — every checksum is pinned from a
published claim (or a git commit), a mismatch hard-fails the build, and CI
never reads from the AUR.

## Local workflow

A `Makefile` wraps the common flows (`make help` for the list):

```bash
make build PKG=sanoid       # makepkg -sf
make test PKG=sanoid        # build, then run check.sh smoke test
make checksums PKG=sanoid   # updpkgsums (local/dev only — see PROVENANCE.md)
make srcinfo PKG=sanoid     # regenerate .SRCINFO
```

Each package directory carries a `.local` marker (build + publish to the
pacman repo) and optionally a `check.sh` smoke test.

## CI maintenance

Every push to `main` builds and publishes the packages whose version
changed. Two manual runs cover the rest:

```bash
gh workflow run build.yml -f force_rebuild=true    # rebuild and republish every package
gh workflow run build.yml -f fix_signatures=true   # re-sign the database and every package (e.g. after a key rotation)
```
