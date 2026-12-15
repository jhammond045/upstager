#!/bin/bash
# One time, on the Mac that builds Upstager: make a self-signed code-signing identity in its
# own keychain. macOS ties the Screen Recording permission to the app's signature; with a
# stable identity the permission survives rebuilds (ad-hoc signatures change every build).
#
# The keychain's password is "upstager": it guards only this local self-signed key, which
# can sign nothing anyone else trusts. The keychain is not added to the search list.
set -euo pipefail

NAME="Upstager Local Signing"
KEYCHAIN="$HOME/Library/Keychains/upstager-signing.keychain-db"
WORK="$(mktemp -d)"
trap 'rm -rf "$WORK"' EXIT

if [ -f "$KEYCHAIN" ] && security find-certificate -c "$NAME" "$KEYCHAIN" >/dev/null 2>&1; then
    echo "already exists in $KEYCHAIN"
    exit 0
fi

cat > "$WORK/cert.cnf" <<EOF
[req]
distinguished_name = dn
x509_extensions = ext
prompt = no
[dn]
CN = $NAME
[ext]
basicConstraints = critical,CA:false
keyUsage = critical,digitalSignature
extendedKeyUsage = critical,codeSigning
EOF

/usr/bin/openssl req -x509 -newkey rsa:2048 -nodes -days 3650 \
    -keyout "$WORK/key.pem" -out "$WORK/cert.pem" -config "$WORK/cert.cnf"
/usr/bin/openssl pkcs12 -export -inkey "$WORK/key.pem" -in "$WORK/cert.pem" \
    -name "$NAME" -out "$WORK/id.p12" -passout pass:upstager

[ -f "$KEYCHAIN" ] || security create-keychain -p upstager "$KEYCHAIN"
security unlock-keychain -p upstager "$KEYCHAIN"
security set-keychain-settings "$KEYCHAIN"  # no auto-lock timeout
security import "$WORK/id.p12" -k "$KEYCHAIN" -P upstager -T /usr/bin/codesign
security set-key-partition-list -S apple-tool:,apple: -s -k upstager "$KEYCHAIN" >/dev/null
echo "created \"$NAME\" in $KEYCHAIN"
