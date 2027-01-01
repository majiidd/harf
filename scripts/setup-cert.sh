#!/bin/bash
# Creates a reusable self-signed local Code Signing certificate ("Harf Local") in the login keychain
# so macOS remembers Microphone and Accessibility permissions across rebuilds.
set -euo pipefail

CERT_NAME="${HARF_CERT_NAME:-Harf Local}"
KEYCHAIN="$HOME/Library/Keychains/login.keychain-db"

if security find-identity -v -p codesigning "$KEYCHAIN" 2>/dev/null | grep -Fq "\"$CERT_NAME\""; then
    echo "Signing certificate '$CERT_NAME' is already installed and trusted."
    exit 0
fi

tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT

cat > "$tmp/cert.cnf" <<EOF
[req]
distinguished_name = req_dn
x509_extensions = v3_codesign
prompt = no

[req_dn]
CN = $CERT_NAME

[v3_codesign]
keyUsage = critical, digitalSignature
extendedKeyUsage = critical, codeSigning
basicConstraints = critical, CA:false
subjectKeyIdentifier = hash
EOF

openssl req -x509 -newkey rsa:2048 -nodes \
    -keyout "$tmp/key.pem" -out "$tmp/cert.pem" \
    -days 3650 -config "$tmp/cert.cnf" 2>/dev/null

# macOS `security import` requires legacy PKCS#12 ciphers with OpenSSL 3; fall back cleanly on LibreSSL/OpenSSL 1.
if openssl pkcs12 -help 2>&1 | grep -q -- "-legacy"; then
    openssl pkcs12 -export -legacy -inkey "$tmp/key.pem" -in "$tmp/cert.pem" \
        -passout pass:harf -out "$tmp/cert.p12"
else
    openssl pkcs12 -export -inkey "$tmp/key.pem" -in "$tmp/cert.pem" \
        -passout pass:harf -out "$tmp/cert.p12"
fi

security import "$tmp/cert.p12" -k "$KEYCHAIN" -P harf -T /usr/bin/codesign
security add-trusted-cert -r trustRoot -p codeSign -k "$KEYCHAIN" "$tmp/cert.pem"

echo "Installed local code-signing certificate '$CERT_NAME'. Rebuilds will now keep macOS permissions."
