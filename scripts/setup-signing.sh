#!/bin/bash
# One-time setup: creates a self-signed code-signing certificate in the user's
# login keychain. After this runs, every build of VoiceScribe is signed with
# the same stable code identity, so the Accessibility / Microphone permission
# grants in System Settings persist across rebuilds.
#
# Idempotent — safe to re-run; it will detect an existing identity and exit.

set -euo pipefail

IDENTITY_NAME="VoiceScribe Dev"
KEYCHAIN="$HOME/Library/Keychains/login.keychain-db"
WORK_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)/../.build/signing-setup"

# Skip if already exists.
if security find-identity -v -p codesigning | grep -q "$IDENTITY_NAME"; then
    echo "Identity '$IDENTITY_NAME' already exists in your keychain. Nothing to do."
    security find-identity -v -p codesigning | grep "$IDENTITY_NAME"
    exit 0
fi

mkdir -p "$WORK_DIR"

# OpenSSL config — codeSigning extKeyUsage is required for codesign to accept
# this cert as a valid code-signing identity.
cat > "$WORK_DIR/openssl.conf" <<EOF
[req]
distinguished_name = req_dn
prompt = no
x509_extensions = v3_req

[req_dn]
CN = $IDENTITY_NAME

[v3_req]
keyUsage = critical, digitalSignature
extendedKeyUsage = critical, codeSigning
basicConstraints = critical, CA:false
EOF

echo "Generating self-signed code-signing certificate..."
openssl req -x509 -newkey rsa:2048 \
    -keyout "$WORK_DIR/key.pem" \
    -out   "$WORK_DIR/cert.pem" \
    -days  36500 -nodes \
    -config     "$WORK_DIR/openssl.conf" \
    -extensions v3_req 2>/dev/null

# Bundle the key + cert into a PKCS#12 for keychain import.
# macOS's `security` tool only accepts a narrow set of PKCS#12 formats; the
# combination below (PBE-SHA1-3DES + SHA1 MAC) is the one it recognises with
# openssl 3.x. Other algorithm choices either fail with "MAC verification
# failed" or "Unknown format in import".
P12_PASS="voicescribe-import-temp"
openssl pkcs12 -export \
    -keypbe  PBE-SHA1-3DES \
    -certpbe PBE-SHA1-3DES \
    -macalg  sha1 \
    -out     "$WORK_DIR/identity.p12" \
    -inkey   "$WORK_DIR/key.pem" \
    -in      "$WORK_DIR/cert.pem" \
    -name    "$IDENTITY_NAME" \
    -passout pass:"$P12_PASS"

echo "Importing into login keychain..."
# -T /usr/bin/codesign adds codesign to the key's access control list, so
# subsequent codesign invocations can use the key without password prompts.
security import "$WORK_DIR/identity.p12" \
    -k "$KEYCHAIN" \
    -P "$P12_PASS" \
    -T /usr/bin/codesign \
    > /dev/null

# Wipe the on-disk key + p12 — the keypair lives in the keychain now.
rm -f "$WORK_DIR/key.pem" "$WORK_DIR/cert.pem" "$WORK_DIR/identity.p12" "$WORK_DIR/openssl.conf"
rmdir "$WORK_DIR" 2>/dev/null || true

echo ""
echo "Done. Verifying:"
# Self-signed certs show as 'CSSMERR_TP_NOT_TRUSTED' under -v but are still
# usable for signing — codesign only needs trust for verification, not creation.
security find-identity -p codesigning | grep "$IDENTITY_NAME" \
    && echo "✓ '$IDENTITY_NAME' registered for code signing"
