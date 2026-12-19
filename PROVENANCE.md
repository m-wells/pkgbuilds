# Provenance & Checksum Policy

How this repository decides which upstream bytes it trusts — for every
package it builds into the `markwells-dev` pacman repository (the personal
channel consumed by the homelab machines).

This is the personal sibling of
[TwoWells/pkgbuilds](https://github.com/TwoWells/pkgbuilds)' PROVENANCE.md
— same principles, same machinery, different audience. Where that repo
distributes TwoWells products to the world, this one serves exactly the
maintainer's own machines.

## Principles

1. **Checksums are normative, not descriptive.** A pin states what the
   artifact _must_ be. When a downloaded artifact disagrees, the build
   fails (`scripts/lint.sh`) — a mismatch is a security signal to
   investigate, never something to re-hash. There is no auto-repair.
2. **Pins are written at bump time, from the most authoritative source
   available.** The update watcher writes the new version _and_ its
   checksum in the same commit, copying a published claim wherever one
   exists.
3. **No AUR reads in CI.** Every dependency this repo's builds need comes
   from the official repos, this repo itself, or a vendored package —
   python-pyngrok, python-asciitree, python-flask-limiter, python-limits,
   python-fpdf2 and python-keeper-mlkem are built here for exactly that
   reason. CI installs no AUR helper, so an AUR-only dependency fails the
   build instead of slipping in.

## Package inventory

Every package is Class 1 (published claim) or Class 1b (content-addressed)
— this repo carries no TOFU pins. A Class 1b source is pinned by full commit
hash and carries a checksum too: the sha512 of that commit's `git archive`,
which makepkg (pacman 6.1+) verifies like any other. No package skips a
checksum.

| Package                     | Upstream artifact                       | Trust anchor                                                                                                                                             |
| --------------------------- | --------------------------------------- | -------------------------------------------------------------------------------------------------------------------------------------------------------- |
| hyprqt6engine               | git repository                          | Class 1b — commit pin: `9063e68`, v0.1.0 plus upstream's own GuiPrivate fix (PR #4); the watcher re-pins from the next release tag                       |
| k3s-bin                     | GitHub release binary                   | Class 1 — the binary's line in the release's `sha256sum-amd64.txt` (GitHub's asset digest agrees); installed unstripped                                  |
| keeper-commander            | PyPI sdist                              | Class 1 — PyPI's published digest (+ tag-pinned LICENSE, static)                                                                                         |
| keeper-secrets-manager-core | PyPI sdist                              | Class 1 — PyPI's published digest                                                                                                                        |
| nvidia-open-dkms-pmstate    | NVIDIA kernel-module source tarball     | Class 1 — sha512 claim from Arch's `nvidia-utils` packaging recipe (`.SRCINFO`); its patch, this repo's own procfs one, is pinned beside it              |
| perl-config-inifiles        | CPAN dist tarball                       | Class 1 — MetaCPAN `checksum_sha256` (legacy sha512 pin converts at next bump)                                                                           |
| python-asciitree            | PyPI sdist                              | Class 1 — PyPI's published digest (LICENSE ships in the sdist)                                                                                           |
| python-flask-limiter        | PyPI sdist                              | Class 1 — PyPI's published digest; upstream's own CI publishes it (Trusted Publishing)                                                                   |
| python-fpdf2                | PyPI sdist                              | Class 1 — PyPI's published digest; upstream's own CI publishes it (Trusted Publishing)                                                                   |
| python-keeper-mlkem         | PyPI sdist                              | Class 1 — PyPI's published digest (LICENSE ships in the sdist); see the note below                                                                       |
| python-limits               | PyPI sdist                              | Class 1 — PyPI's published digest; upstream's own CI publishes it (Trusted Publishing)                                                                   |
| python-pyngrok              | PyPI sdist                              | Class 1 — PyPI's published digest (+ tag-pinned LICENSE, static)                                                                                         |
| sanoid                      | git repository                          | Class 1b — commit pin resolved from the release tag                                                                                                      |
| tuxedo-drivers-dkms         | GitLab release file (`src-any.tar.zst`) | Class 1 — the sha256 GitLab's package registry lists for it; it is the input of TUXEDO's own Arch package, whose files this one reproduces byte for byte |

**python-keeper-mlkem** has no public source to check a release against.
The project is Keeper's: Keeper's own QRC documentation
(<https://docs.keeper.io/keeperpam/commander-cli/commander-installation-setup/quantum-resistant-cryptography-qrc>)
lists it as Commander's required package and links this PyPI project. But its
PyPI owner is an individual account (`sec_manager`, whose only project it
is), not the `keeper_security` organization that owns keepercommander and
keeper-secrets-manager-core, and the source repo it names
(Keeper-Security/commander-qrc) is not public. So the 1.0.2 pin was checked
against Keeper's public Commander repo instead, where the code began: PR
#1638, by a developer with write access, carried it in
`keepercommander/qrc/mlkem/` (commit `fcb509c`, 2025-10-14) before moving it
out (`0c1f854`) to the package, which PyPI received on 2025-11-26. The sdist's
C extension is byte-identical to that commit's `fastmathmodule.c`, and its
Python is the same code minus the pure-Python fallback, with one class
renamed. Its encapsulation also interoperates with OpenSSL's ML-KEM-1024. A
later release would have no such twin to diff against, so its watcher never
bumps it: it opens a GitHub issue for the new version
(`scripts/packages/python-keeper-mlkem.sh`, one issue per version), and a
human reads the diff and bumps it by hand, with the command the issue gives.

Static LICENSE pins change only when the license text does; verification
then hard-fails until a human re-pins deliberately.

## Machinery map

- **Pinning** — `scripts/lib/common.sh`: `check_pypi` / `check_cpan` /
  `check_gitlab_release_registry` (registry digests),
  `check_github_release_pinned` (commit pins, each with its `git archive`
  checksum from `git_source_checksum`, which computes it as makepkg does),
  and the Arch-recipe read in `scripts/packages/nvidia-open-dkms-pmstate.sh`.
  All pin paths verify their rewrite landed.
- **Verification** — `scripts/lint.sh` runs `makepkg --verifysource` for
  every package on every build; any mismatch fails the run.
- **Isolation** — `scripts/ci/build.sh` resolves dependencies with
  `makepkg -s` (pacman only), and `scripts/ci/setup.sh` installs no AUR
  helper: what a build may pull in is the official repos, this repo's
  published packages and the run's local repo. Published packages install
  only with a good signature from the repo key, which CI takes from
  `keys/markwells-dev.asc` in the checkout (`SigLevel = Required`).
- **Signing** — `scripts/ci/publish.sh` signs every package it publishes,
  and the database, with the repo key. `scripts/ci/release.sh` refuses to
  publish if any signature is missing or does not verify, and ships exactly
  the packages the database lists. Clients (README) and CI (above) install
  them only with a good signature. The `fix_signatures` workflow input signs
  the database and every package again, as a key rotation needs.
- **Hygiene** — `scripts/lint.sh` fails the build on any `SKIP` checksum or
  plain `http://` source, read from makepkg's own parse of each PKGBUILD.
  The `forbid-checksum-skip` and `enforce-https-sources` hooks in
  `.pre-commit-config.yaml` catch the same before a commit, where installed.

## Adding a package

Same anchor ladder as the TwoWells repo: registry digest, then another
distro's reviewed pin, then a commit pin, then TOFU only with a documented
path out. Every new package gets an inventory row — and keeps this repo's
"no AUR reads in CI" property: if it needs an AUR-only dependency, vendor
that dependency here first.
