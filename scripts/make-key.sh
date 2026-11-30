#!/bin/sh
# Make the VictoriOS archive signing key (once):
#   sh scripts/make-key.sh <folder outside any repo>
# Writes there:
#   victorios-archive-secret.asc  the secret key: paste it into the organization secret
#                                 APT_SIGNING_KEY, keep an offline backup, then delete it here
# and into keys/ of this repo (to commit): the public key and its fingerprint, which the
# VictoriOS image pins (victorios/hooks/10-apt-sources.sh).
set -eu
HERE=$(cd "$(dirname "$0")/.." && pwd)
DEST=$1
case $(cd "$DEST" && pwd)/ in "$HERE"/*) echo "make-key: put the secret key outside this repo" >&2; exit 1 ;; esac

GNUPGHOME=$(mktemp -d)
export GNUPGHOME
trap 'rm -rf "$GNUPGHOME"' EXIT
gpg --batch --pinentry-mode loopback --passphrase '' \
    --quick-generate-key "VictoriOS Archive Signing Key" rsa4096 sign 5y
fpr=$(gpg --batch --list-secret-keys --with-colons | awk -F: '$1 == "fpr" { print $10; exit }')

umask 077
gpg --batch --armor --export-secret-keys "$fpr" > "$DEST/victorios-archive-secret.asc"
umask 022
gpg --batch --armor --export "$fpr" > "$HERE/keys/victorios-archive-keyring.asc"
echo "$fpr" > "$HERE/keys/FINGERPRINT"
echo "fingerprint: $fpr"
echo "secret key:  $DEST/victorios-archive-secret.asc (to the APT_SIGNING_KEY secret, then delete)"
