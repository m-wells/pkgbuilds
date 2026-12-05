#!/bin/bash

# Watch, never bump: this pin rests on less than the other PyPI pins (an
# individual PyPI owner, a private source repo; see PROVENANCE.md), and a
# watcher bump lands on main and ships without review. So a new release opens
# a GitHub issue instead (one per version, ever: a closed one is not
# reopened), for a human to read its diff and then bump by hand with
#   bash -c 'source scripts/lib/common.sh && check_pypi python-keeper-mlkem keeper-mlkem'
echo "Checking python-keeper-mlkem via PyPI (flag only, no bump)..."

latest_ver=$(curl -s "https://pypi.org/pypi/keeper-mlkem/json" | jq -r .info.version)
current_ver=$(get_local_version "$REPO_ROOT/pkgs/python-keeper-mlkem/PKGBUILD")

if [ -z "$latest_ver" ] || [ "$latest_ver" == "null" ]; then
    echo "::error::Failed to check version for python-keeper-mlkem"
    exit 1
fi

if [ "$latest_ver" == "$current_ver" ]; then
    echo "python-keeper-mlkem is up to date ($current_ver)"
    exit 0
fi

echo "::warning::keeper-mlkem $latest_ver is on PyPI (pinned: $current_ver). Not bumped automatically: read its diff, then bump by hand (see PROVENANCE.md)."

# Outside CI (a local run), the warning above is the whole report.
if [ -z "$CI" ] || [ -z "$GH_TOKEN" ]; then
    exit 0
fi

title="Review keeper-mlkem $latest_ver before bumping python-keeper-mlkem"
if ! existing=$(gh issue list --state all --search "in:title \"keeper-mlkem $latest_ver\"" --json title |
    jq --arg t "$title" '[.[] | select(.title == $t)] | length'); then
    echo "::error::Could not search issues for an existing review issue"
    exit 1
fi
if [ "$existing" != "0" ]; then
    echo "Review issue for keeper-mlkem $latest_ver already exists"
    exit 0
fi

pypi="https://files.pythonhosted.org/packages/source/k/keeper-mlkem"
body="@${GITHUB_REPOSITORY_OWNER} keeper-mlkem **$latest_ver** is on PyPI; python-keeper-mlkem is pinned to **$current_ver**. The watcher does not bump this package by itself (PROVENANCE.md, the python-keeper-mlkem note): its source is not public, so read the release before trusting it.

1. Diff the release against the pinned one:
   \`\`\`sh
   d=\$(mktemp -d) && cd \"\$d\"
   curl -sfLO $pypi/keeper_mlkem-$current_ver.tar.gz
   curl -sfLO $pypi/keeper_mlkem-$latest_ver.tar.gz
   for f in *.tar.gz; do tar xzf \"\$f\"; done
   diff -ru keeper_mlkem-$current_ver keeper_mlkem-$latest_ver
   \`\`\`
   Look for new imports, I/O, network or process calls, and changes to the C extension or the hash/PRF helpers.
2. If it is sound, bump it (pins PyPI's published digest) and push:
   \`\`\`sh
   bash -c 'source scripts/lib/common.sh && check_pypi python-keeper-mlkem keeper-mlkem'
   \`\`\`
3. Close this issue. Closing it without bumping is fine too: it is not reopened for this version.

Release: https://pypi.org/project/keeper-mlkem/$latest_ver/"

if gh issue create --title "$title" --body "$body"; then
    echo "Opened review issue for keeper-mlkem $latest_ver"
else
    echo "::error::Failed to open review issue for keeper-mlkem $latest_ver"
    exit 1
fi
