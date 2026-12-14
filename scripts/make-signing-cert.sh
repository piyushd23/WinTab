#!/bin/bash
# Creates the self-signed certificate that gives WinTab a lasting identity, in the login keychain.
# Run once, by the maintainer. Keep a backup (Keychain Access > export as .p12): installed copies only
# accept updates signed with this same certificate.
set -euo pipefail
NAME="WinTab Self-Signed"
if security find-certificate -c "$NAME" >/dev/null 2>&1; then
    echo "\"$NAME\" already exists." >&2
    exit 1
fi
umask 077
WORK="$(mktemp -d)"
trap 'rm -rf "$WORK"' EXIT
cat > "$WORK/cert.conf" <<CONF
[req]
distinguished_name = name
x509_extensions = extensions
prompt = no
[name]
CN = $NAME
[extensions]
basicConstraints = critical, CA:false
keyUsage = critical, digitalSignature
extendedKeyUsage = critical, codeSigning
CONF
PASSWORD="$(/usr/bin/openssl rand -hex 24)"
/usr/bin/openssl req -x509 -newkey rsa:3072 -sha256 -days 7300 -nodes \
    -config "$WORK/cert.conf" -keyout "$WORK/key.pem" -out "$WORK/cert.pem" 2>/dev/null
/usr/bin/openssl pkcs12 -export -name "$NAME" -inkey "$WORK/key.pem" -in "$WORK/cert.pem" \
    -out "$WORK/identity.p12" -passout "pass:$PASSWORD"
# Only codesign may use the key without asking.
security import "$WORK/identity.p12" -k "$(security login-keychain | tr -d ' "')" -P "$PASSWORD" -T /usr/bin/codesign
