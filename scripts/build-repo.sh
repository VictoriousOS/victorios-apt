#!/bin/sh
# Build a signed apt repository from a folder of .deb files:
#   sh scripts/build-repo.sh <debs dir> <output dir> [key id]
# Output: pool/, dists/$SUITE/{InRelease,Release,Release.gpg,main/binary-*/Packages*} and
# the public key (victorios-archive-keyring.gpg binary, .asc armored). Signs with the
# secret key in $GNUPGHOME (the key id, or its only secret key). Needs dpkg-dev, apt-utils, gpg.
set -eu
HERE=$(cd "$(dirname "$0")/.." && pwd)
. "$HERE/config.sh"
DEBS=$1
OUT=$2
KEY=${3:-}
fail() { echo "build-repo: $*" >&2; exit 1; }

[ -d "$DEBS" ] || fail "no folder $DEBS"
DEBS=$(cd "$DEBS" && pwd)   # the packages are read from inside $OUT
set -- "$DEBS"/*.deb
[ -e "$1" ] || fail "no .deb files in $DEBS"
if [ -z "$KEY" ]; then
    KEY=$(gpg --batch --list-secret-keys --with-colons | awk -F: '$1 == "fpr" { print $10; exit }')
fi
[ -n "$KEY" ] || fail "no secret key to sign with (GNUPGHOME=${GNUPGHOME:-~/.gnupg})"

rm -rf "$OUT"
mkdir -p "$OUT"
cd "$OUT"

# pool/main/<initial>/<package>/<file>.deb, as in Debian's archive
for deb in "$@"; do
    pkg=$(dpkg-deb -f "$deb" Package) || fail "not a package: $deb"
    case $pkg in lib?*) dir=$(printf %s "$pkg" | cut -c1-4) ;; *) dir=$(printf %s "$pkg" | cut -c1) ;; esac
    mkdir -p "pool/$COMPONENT/$dir/$pkg"
    cp "$deb" "pool/$COMPONENT/$dir/$pkg/"
done

# Packages indexes: architecture "all" packages are listed for every architecture, as
# Ubuntu does
for arch in $ARCHES; do
    d="dists/$SUITE/$COMPONENT/binary-$arch"
    mkdir -p "$d"
    apt-ftparchive --arch "$arch" packages "pool/$COMPONENT" > "$d/Packages"
    gzip -9kn "$d/Packages"
    xz -9k "$d/Packages"
    [ -s "$d/Packages" ] || fail "empty index for $arch"
done

apt-ftparchive \
    -o "APT::FTPArchive::Release::Origin=VictoriOS" \
    -o "APT::FTPArchive::Release::Label=VictoriOS" \
    -o "APT::FTPArchive::Release::Suite=$SUITE" \
    -o "APT::FTPArchive::Release::Codename=$SUITE" \
    -o "APT::FTPArchive::Release::Architectures=$ARCHES" \
    -o "APT::FTPArchive::Release::Components=$COMPONENT" \
    -o "APT::FTPArchive::Release::Description=VictoriOS packages" \
    release "dists/$SUITE" > "dists/$SUITE/Release.new"
mv "dists/$SUITE/Release.new" "dists/$SUITE/Release"

gpg --batch --yes --local-user "$KEY" --clearsign -o "dists/$SUITE/InRelease" "dists/$SUITE/Release"
gpg --batch --yes --local-user "$KEY" --armor --detach-sign -o "dists/$SUITE/Release.gpg" "dists/$SUITE/Release"

# the public key, in both forms (apt wants .gpg binary or .asc armored, by extension)
gpg --batch --export "$KEY" > victorios-archive-keyring.gpg
gpg --batch --armor --export "$KEY" > victorios-archive-keyring.asc
touch .nojekyll                      # GitHub Pages: serve every file as is

echo "build-repo: $(find pool -name '*.deb' | wc -l) packages, signed by $KEY"
