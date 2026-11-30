#!/bin/sh
# Download the .deb files of the newest $KEEP releases of every repo in config.sh:
#   GH_TOKEN=... sh scripts/collect.sh <debs dir>
# A repo without releases (or not created yet) is skipped with a warning. Needs gh.
set -eu
HERE=$(cd "$(dirname "$0")/.." && pwd)
. "$HERE/config.sh"
OUT=$1
mkdir -p "$OUT"

for repo in $REPOS; do
    case $repo in */*) ;; *) repo=$ORG/$repo ;; esac
    tags=$(gh release list --repo "$repo" --limit "$KEEP" --exclude-drafts --exclude-pre-releases \
               --json tagName --jq '.[].tagName' 2>/dev/null) || {
        echo "collect: $repo: no releases (skipped)" >&2
        continue
    }
    for tag in $tags; do
        gh release download "$tag" --repo "$repo" --pattern '*.deb' --dir "$OUT" --skip-existing \
            || echo "collect: $repo $tag: no .deb files" >&2
    done
done
ls -1 "$OUT"
