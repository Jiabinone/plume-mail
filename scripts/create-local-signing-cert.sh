#!/usr/bin/env bash
set -euo pipefail

CERT_NAME="${1:-Plume Mail Local Dev}"
DAYS="${2:-3650}"
KEYCHAIN="${HOME}/Library/Keychains/login.keychain-db"
OPENSSL_BIN="/usr/bin/openssl"

if [ ! -x "$OPENSSL_BIN" ]; then
  OPENSSL_BIN="$(command -v openssl)"
fi

# Idempotency: reuse existing valid code-signing identity if already present
if security find-identity -v -p codesigning "$KEYCHAIN" 2>/dev/null | grep -qF "\"${CERT_NAME}\""; then
  echo "Code-signing identity already exists and is trusted: ${CERT_NAME}"
  security find-identity -v -p codesigning "$KEYCHAIN" | grep -F "\"${CERT_NAME}\""
  security find-certificate -c "$CERT_NAME" -p "$KEYCHAIN" | "$OPENSSL_BIN" x509 -noout -subject -dates
  exit 0
fi

TMP_DIR="$(mktemp -d)"
chmod 700 "$TMP_DIR"
trap 'rm -rf "$TMP_DIR"' EXIT

CNF_FILE="$TMP_DIR/codesign.cnf"
KEY_FILE="$TMP_DIR/codesign.key"
CERT_PEM="$TMP_DIR/codesign.pem"
P12_FILE="$TMP_DIR/codesign.p12"
P12_PASS="$("$OPENSSL_BIN" rand -hex 24)"

cat > "$CNF_FILE" <<EOF
[req]
distinguished_name = req_dn
x509_extensions = v3_ext
prompt = no

[req_dn]
CN = ${CERT_NAME}

[v3_ext]
basicConstraints = critical, CA:TRUE
keyUsage = critical, digitalSignature, keyCertSign
extendedKeyUsage = codeSigning
subjectKeyIdentifier = hash
EOF

echo "[1/3] Generating 2048-bit RSA self-signed code-signing certificate (${CERT_NAME}, ${DAYS} days)..."
"$OPENSSL_BIN" req -x509 -newkey rsa:2048 -nodes \
  -keyout "$KEY_FILE" \
  -out "$CERT_PEM" \
  -days "$DAYS" \
  -config "$CNF_FILE" \
  -extensions v3_ext

"$OPENSSL_BIN" pkcs12 -export \
  -inkey "$KEY_FILE" \
  -in "$CERT_PEM" \
  -name "$CERT_NAME" \
  -passout "pass:${P12_PASS}" \
  -out "$P12_FILE"

echo "[2/3] Importing certificate and private key into ${KEYCHAIN}..."
security import "$P12_FILE" \
  -k "$KEYCHAIN" \
  -P "$P12_PASS" \
  -T /usr/bin/codesign \
  -T /usr/bin/security

echo "[3/3] Setting Code Signing trust in ${KEYCHAIN} (approve Touch ID / password prompt if shown)..."
security add-trusted-cert -r trustRoot -p codeSign -k "$KEYCHAIN" "$CERT_PEM"

echo "=== Installed Code-Signing Identity ==="
security find-identity -v -p codesigning "$KEYCHAIN" | grep -F "\"${CERT_NAME}\""
security find-certificate -c "$CERT_NAME" -p "$KEYCHAIN" | "$OPENSSL_BIN" x509 -noout -subject -dates
