#!/usr/bin/env bash
# Create RAUC development keys for signing update bundles.
#
#   scripts/rauc-dev-keys.sh [build-dir]      (default: /work/build)
#
# Writes <build-dir>/../rauc-keys/ (outside git; local.conf points there):
#   ca.cert.pem                CA certificate: goes into the image (/etc/rauc/ca.cert.pem)
#   development-1.cert.pem     signing certificate  } used by bitbake to sign bundles
#   development-1.key.pem      signing private key  }
#   ca/                        the whole CA, incl. its private key (to make more signing keys)
#
# Keep this directory (and a backup): a board only installs bundles signed with a key
# from the CA its image was built with. New keys = the board needs a full re-flash.
set -euo pipefail

REPO=$(cd "$(dirname "$0")/.." && pwd)
BUILD=${1:-/work/build}
KEYS=$(realpath -m "$BUILD/../rauc-keys")

if [ -e "$KEYS/ca.cert.pem" ]; then
    echo "$KEYS already has keys; not overwriting them." >&2
    exit 1
fi

TMP=$(mktemp -d)
trap 'rm -rf "$TMP"' EXIT
(cd "$TMP" && bash "$REPO/meta-rauc/scripts/openssl-ca.sh" >/dev/null 2>&1) \
    || { echo "openssl-ca.sh failed" >&2; exit 1; }

mkdir -p "$KEYS"
chmod 700 "$KEYS"
cp -r "$TMP/openssl-ca" "$KEYS/ca"
cp "$TMP/openssl-ca/dev/ca.cert.pem" "$KEYS/"
cp "$TMP/openssl-ca/dev/development-1.cert.pem" "$KEYS/"
cp "$TMP/openssl-ca/dev/private/development-1.key.pem" "$KEYS/"
chmod 600 "$KEYS/development-1.key.pem"

echo "RAUC development keys written to $KEYS:"
ls -l "$KEYS"
openssl x509 -in "$KEYS/ca.cert.pem" -noout -subject -enddate
