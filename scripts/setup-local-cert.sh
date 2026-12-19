#!/usr/bin/env bash
set -euo pipefail

# Creates a persistent 10-year local self-signed Code Signing certificate ("Daozai Local Signing")
# in the current user's login keychain with non-interactive access granted to `/usr/bin/codesign`.
# Once installed, `scripts/bundle.sh` automatically signs local builds with this stable identity
# so macOS TCC permissions (Accessibility, Calendar, Automation, Bluetooth) persist across rebuilds.

CERT_NAME="${1:-Daozai Local Signing}"
LOGIN_KEYCHAIN="$(security default-keychain -d user | tr -d ' "')"

if security find-certificate -c "$CERT_NAME" "$LOGIN_KEYCHAIN" >/dev/null 2>&1; then
    echo "==> Local code-signing certificate '$CERT_NAME' already exists in $LOGIN_KEYCHAIN"
    exit 0
fi

TMP_DIR="$(mktemp -d)"
trap 'rm -rf "$TMP_DIR"' EXIT

cat > "$TMP_DIR/cert.cfg" << EOF
[ req ]
default_bits       = 2048
distinguished_name = req_dn
x509_extensions    = v3_codesign
prompt             = no

[ req_dn ]
CN = ${CERT_NAME}

[ v3_codesign ]
basicConstraints = critical, CA:FALSE
keyUsage         = critical, digitalSignature
extendedKeyUsage = critical, codeSigning
EOF

echo "==> Generating 10-year local code-signing identity: $CERT_NAME"
openssl req -x509 -newkey rsa:2048 -nodes \
    -keyout "$TMP_DIR/key.pem" \
    -out "$TMP_DIR/cert.pem" \
    -days 3650 \
    -config "$TMP_DIR/cert.cfg" >/dev/null 2>&1

# Package PKCS#12 using legacy-compatible ciphers so macOS `security import` accepts it cleanly
openssl pkcs12 -export \
    -out "$TMP_DIR/identity.p12" \
    -inkey "$TMP_DIR/key.pem" \
    -in "$TMP_DIR/cert.pem" \
    -name "$CERT_NAME" \
    -passout pass:daozai-local \
    -legacy >/dev/null 2>&1 || \
openssl pkcs12 -export \
    -out "$TMP_DIR/identity.p12" \
    -inkey "$TMP_DIR/key.pem" \
    -in "$TMP_DIR/cert.pem" \
    -name "$CERT_NAME" \
    -passout pass:daozai-local >/dev/null 2>&1

security import "$TMP_DIR/identity.p12" \
    -k "$LOGIN_KEYCHAIN" \
    -P "daozai-local" \
    -T /usr/bin/codesign \
    -T /usr/bin/security >/dev/null

echo "==> Installed '$CERT_NAME' into $LOGIN_KEYCHAIN (authorized for /usr/bin/codesign)"
security find-identity -p codesigning "$LOGIN_KEYCHAIN" | grep -F "$CERT_NAME" || true
