#!/bin/bash

# Follow k3s's stable channel: update.k3s.io redirects it to the release it
# is on. Pin the binary's line in that release's sha256sum-amd64.txt, and
# require GitHub's digest for the asset to agree. Only the first checksum
# moves: the unit's and the environment file's pin this repo's own files.
#
# Refused, for a human to look at: a tag that is not a plain release
# (vX.Y.Z+k3sN), a version older than the PKGBUILD's (perform_update moves
# to any version that differs), and a jump of more than one minor version,
# as Kubernetes upgrades a cluster one minor version at a time. The version
# checks use sort -V: the watcher's Ubuntu runner has no vercmp.
echo "Checking k3s-stable-bin via k3s's stable channel..."

_pkgbuild="$REPO_ROOT/pkgs/k3s-stable-bin/PKGBUILD"
_url=$(curl -s -o /dev/null -w '%{redirect_url}' https://update.k3s.io/v1-release/channels/stable)
_tag=${_url##*/}
_tag=${_tag//%2B/+}
if [ -z "$_url" ] || [ -z "$_tag" ]; then
    echo "Failed to check version for k3s-stable-bin"
    return 0
fi
if ! [[ "$_tag" =~ ^v([0-9]+)\.([0-9]+)\.[0-9]+\+k3s[0-9]+$ ]]; then
    echo "::error::k3s's stable channel names '${_tag}', which is not a release tag — skipping"
    return 1
fi
_major=${BASH_REMATCH[1]}
_minor=${BASH_REMATCH[2]}
_ver=${_tag#v}
_old=$(get_local_version "$_pkgbuild")

if [ "$_ver" = "$_old" ]; then
    perform_update "k3s-stable-bin" "$_ver"
    return
fi
if [ "$(printf '%s\n' "$_ver" "$_old" | sort -V | tail -n1)" != "$_ver" ]; then
    echo "::error::k3s's stable channel names ${_tag}, older than k3s-stable-bin ${_old} — skipping"
    return 1
fi
if ! [[ "$_old" =~ ^([0-9]+)\.([0-9]+)\. ]] ||
    [ "${BASH_REMATCH[1]}" != "$_major" ] || [ "$_minor" -gt $((BASH_REMATCH[2] + 1)) ]; then
    echo "::error::k3s's stable channel moved from ${_old} to ${_ver}, more than one minor version — skipping; upgrade one minor at a time by hand"
    return 1
fi

_sum=$(curl -sfL "https://github.com/k3s-io/k3s/releases/download/${_tag}/sha256sum-amd64.txt" |
    awk '$2 == "k3s" { print $1 }')
_digest=$(curl -s "https://api.github.com/repos/k3s-io/k3s/releases/tags/${_tag//+/%2B}" |
    jq -r '.assets[]? | select(.name == "k3s") | .digest // empty')
if ! [[ "$_sum" =~ ^[0-9a-f]{64}$ ]]; then
    echo "::error::${_tag}'s sha256sum-amd64.txt does not list k3s exactly once — skipping bump"
    return 1
fi
if [ "$_digest" != "sha256:${_sum}" ]; then
    echo "::error::GitHub's digest for ${_tag}'s k3s ('${_digest}') does not match its sha256sum-amd64.txt (${_sum}) — skipping bump"
    return 1
fi

UPDATE_PIN_SUMS="$(pin_first_checksum "$_pkgbuild" "$_sum")" \
    perform_update "k3s-stable-bin" "$_ver"
