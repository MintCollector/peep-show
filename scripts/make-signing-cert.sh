#!/bin/bash
# Creates a stable self-signed code-signing identity ("Peep Show Local Signing") for local builds.
# TCC keys the Accessibility grant to the code signature; an ad hoc signature changes every build,
# so macOS would forget the grant after each rebuild. A real (self-signed) certificate keeps it.
# Local-only: not trusted by Gatekeeper, produces nothing distributable.
# Same approach as James's other apps. Run via: make cert
set -euo pipefail

NAME="${1:-Peep Show Local Signing}"
KEYCHAIN="${KEYCHAIN:-$HOME/Library/Keychains/login.keychain-db}"
WORK="$(mktemp -d)"
trap 'rm -rf "$WORK"' EXIT

if security find-identity -v -p codesigning | grep -qF "$NAME"; then
    echo "Identity '$NAME' already exists — nothing to do."
    exit 0
fi

cat > "$WORK/openssl.cnf" <<CNF
[ req ]
distinguished_name = dn
x509_extensions    = ext
prompt             = no
[ dn ]
CN = $NAME
[ ext ]
basicConstraints       = critical,CA:false
keyUsage               = critical,digitalSignature
extendedKeyUsage       = critical,codeSigning
subjectKeyIdentifier   = hash
CNF

openssl req -x509 -newkey rsa:2048 -sha256 -days 3650 -nodes \
    -keyout "$WORK/key.pem" -out "$WORK/cert.pem" -config "$WORK/openssl.cnf" 2>/dev/null
# -legacy: Apple's Security framework can't read OpenSSL 3's default PKCS#12 encoding.
openssl pkcs12 -export -legacy -out "$WORK/identity.p12" -inkey "$WORK/key.pem" -in "$WORK/cert.pem" \
    -name "$NAME" -passout pass:temp 2>/dev/null
security import "$WORK/identity.p12" -k "$KEYCHAIN" -P temp -T /usr/bin/codesign -T /usr/bin/security
echo "macOS may ask for your login password to trust the certificate for code signing."
security add-trusted-cert -r trustRoot -p codeSign -k "$KEYCHAIN" "$WORK/cert.pem"
security find-identity -v -p codesigning | grep -qF "$NAME" && echo "Ready: $NAME"
