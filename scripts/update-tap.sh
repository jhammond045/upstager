#!/bin/bash
# Write the Homebrew cask for a release into the tap (github.com/jhammond045/homebrew-tap) and
# push it. Needs push access: gh's login locally, or TAP_TOKEN in CI.
#
#   scripts/update-tap.sh 0.2.0 [<sha256 of Upstager-0.2.0.zip>]
set -euo pipefail
VERSION="${1:?version}"
VERSION="${VERSION#v}"
REPO=jhammond045/upstager
TAP=jhammond045/homebrew-tap
SHA="${2:-}"
if [ -z "$SHA" ]; then
    SHA=$(curl -fsSL "https://github.com/$REPO/releases/download/v$VERSION/SHA256SUMS.txt" | awk -v f="Upstager-$VERSION.zip" '$2 == f { print $1 }')
fi
[ -n "$SHA" ] || { echo "no checksum for Upstager-$VERSION.zip" >&2; exit 1; }

WORK=$(mktemp -d)
trap 'rm -rf "$WORK"' EXIT
if [ -n "${TAP_TOKEN:-}" ]; then
    git clone -q "https://x-access-token:$TAP_TOKEN@github.com/$TAP.git" "$WORK/tap"
else
    gh repo clone "$TAP" "$WORK/tap" -- -q
fi
mkdir -p "$WORK/tap/Casks"
sed -e "s/@VERSION@/$VERSION/g" -e "s/@SHA256@/$SHA/g" "$(dirname "$0")/../packaging/upstager.rb.in" > "$WORK/tap/Casks/upstager.rb"
cd "$WORK/tap"
git add Casks/upstager.rb
if git diff --cached --quiet; then
    echo "tap already has Upstager $VERSION"
    exit 0
fi
git -c user.name="${GIT_AUTHOR_NAME:-Upstager Release}" -c user.email="${GIT_AUTHOR_EMAIL:-521484+jhammond045@users.noreply.github.com}" \
    commit -q -m "upstager $VERSION"
git push -q origin HEAD
echo "tap updated to Upstager $VERSION"
