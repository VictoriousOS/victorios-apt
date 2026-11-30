#!/bin/sh
# Build a signed repository from test packages with a throwaway key, serve it over HTTP and
# use it with apt as VictoriOS does: install, upgrade to a new release, refuse tampering.
#   docker run --rm -v "$PWD:/src:ro" ubuntu:26.04 sh /src/tests/repo-test.sh
set -eu
SRC=${SRC:-/src}
export DEBIAN_FRONTEND=noninteractive
step() { printf '\n== %s\n' "$*"; }
fail() { echo "FAIL: $*" >&2; exit 1; }

step "setup"
apt-get update -qq >/dev/null
apt-get install -y -qq dpkg-dev apt-utils gpg python3 xz-utils >/dev/null
. "$SRC/config.sh"
W=$(mktemp -d)

# a test package: arch, version
mkdeb() {
    d="$W/pkg-$1-$2"
    mkdir -p "$d/DEBIAN" "$d/usr/share/victorios-test"
    printf 'Package: victorios-test-%s\nVersion: %s\nArchitecture: %s\nMaintainer: VictoriOS <noreply@example.invalid>\nDescription: test package\n' \
        "$1" "$2" "$1" > "$d/DEBIAN/control"
    echo "$2" > "$d/usr/share/victorios-test/$1"
    dpkg-deb -b --root-owner-group "$d" "$W/debs/victorios-test-${1}_${2}_$1.deb" >/dev/null
}

step "the signing key (throwaway, made by make-key.sh)"
mkdir -p "$W/secret" "$W/apt"
cp -r "$SRC" "$W/apt-src"
sh "$W/apt-src/scripts/make-key.sh" "$W/secret"
FPR=$(cat "$W/apt-src/keys/FINGERPRINT")
GNUPGHOME=$(mktemp -d)
export GNUPGHOME
gpg --batch -q --import "$W/secret/victorios-archive-secret.asc"

step "release 1: build the repository"
mkdir -p "$W/debs"
mkdeb all 1.0
mkdeb amd64 1.0
# relative folders, as the publish workflow passes them
(cd "$W" && sh "$SRC/scripts/build-repo.sh" debs www)
for f in InRelease Release Release.gpg main/binary-amd64/Packages main/binary-amd64/Packages.gz main/binary-amd64/Packages.xz; do
    [ -s "$W/www/dists/$SUITE/$f" ] || fail "missing dists/$SUITE/$f"
done
grep -q '^Package: victorios-test-all$' "$W/www/dists/$SUITE/main/binary-amd64/Packages" || fail "arch all not listed"

step "apt uses it (pinned key, as the image installs it)"
(cd "$W/www" && exec python3 -m http.server 8765 >/dev/null 2>&1) &
sleep 1
install -D -m 644 "$W/www/victorios-archive-keyring.gpg" /usr/share/keyrings/victorios-archive-keyring.gpg
got=$(gpg --homedir "$(mktemp -d)" -q --show-keys --with-colons /usr/share/keyrings/victorios-archive-keyring.gpg | awk -F: '$1 == "fpr" { print $10; exit }')
[ "$got" = "$FPR" ] || fail "published key $got, expected $FPR"
cat > /etc/apt/sources.list.d/victorios.sources <<EOF
Types: deb
URIs: http://127.0.0.1:8765
Suites: $SUITE
Components: main
Architectures: amd64
Signed-By: /usr/share/keyrings/victorios-archive-keyring.gpg
EOF
apt-get update 2>&1 | tee /tmp/u.log | grep -E "^(W|E):" && fail "apt-get update complained"
apt-get install -y -qq victorios-test-all victorios-test-amd64 >/dev/null || fail "install"
[ "$(cat /usr/share/victorios-test/all)" = 1.0 ] || fail "wrong version installed"

step "release 2: an upgrade"
mkdeb all 1.1
sh "$SRC/scripts/build-repo.sh" "$W/debs" "$W/www.new"
rm -rf "$W/www.old" && mv "$W/www" "$W/www.old" && mv "$W/www.new" "$W/www"
apt-get update -qq
apt list --upgradable 2>/dev/null | grep -q 'victorios-test-all/.*1.1' || fail "1.1 not offered as an upgrade"
apt-get upgrade -y -qq >/dev/null
[ "$(cat /usr/share/victorios-test/all)" = 1.1 ] || fail "not upgraded"
apt-cache policy victorios-test-all | grep -q 1.0 || fail "the older release isn't kept for rollback"

step "tampering is refused"
sed -i 's/^Description: test package$/Description: evil/' "$W/www/dists/$SUITE/main/binary-amd64/Packages"
rm "$W/www/dists/$SUITE/main/binary-amd64/Packages.gz" "$W/www/dists/$SUITE/main/binary-amd64/Packages.xz"
rm -rf /var/lib/apt/lists/127.0.0.1*
apt-get update >/tmp/u.log 2>&1 && ! grep -q "Hash Sum mismatch\|^E:" /tmp/u.log && fail "a modified index was accepted"
grep -E "^(E|W):" /tmp/u.log | head -3
# a Release signed by another key
cp -r "$W/www.old" "$W/www.bad"
rm -rf "$W/www" && mv "$W/www.bad" "$W/www"
other=$(mktemp -d)
GNUPGHOME=$other gpg --batch -q --pinentry-mode loopback --passphrase '' --quick-generate-key "Someone Else" rsa2048 sign 1d
GNUPGHOME=$other gpg --batch --yes --clearsign -o "$W/www/dists/$SUITE/InRelease" "$W/www/dists/$SUITE/Release"
rm -f "$W/www/dists/$SUITE/Release.gpg"
rm -rf /var/lib/apt/lists/127.0.0.1*
apt-get update >/tmp/u.log 2>&1 && ! grep -q "NO_PUBKEY\|not signed\|^E:" /tmp/u.log && fail "a foreign signature was accepted"
grep -E "^(E|W):" /tmp/u.log | head -3

printf '\nALL OK\n'
