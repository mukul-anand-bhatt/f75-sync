#!/bin/zsh
# Optional: creates a signing certificate that exists only on this Mac, so macOS
# keeps the app's permissions when you rebuild. build.sh uses it when present.
# To undo: delete "F75 Sync Local Signing" in Keychain Access.
set -e
NAME="F75 Sync Local Signing"
security find-certificate -c "$NAME" >/dev/null 2>&1 && { echo "already there"; exit 0; }
T=$(mktemp -d); trap 'rm -rf "$T"' EXIT; chmod 700 "$T"
cat > "$T/c.cnf" <<C
[req]
distinguished_name=dn
x509_extensions=ext
prompt=no
[dn]
CN=$NAME
[ext]
basicConstraints=critical,CA:false
keyUsage=critical,digitalSignature
extendedKeyUsage=critical,codeSigning
C
PASS=$(/usr/bin/openssl rand -hex 16)
/usr/bin/openssl req -x509 -newkey rsa:2048 -nodes -days 3650 -config "$T/c.cnf" -keyout "$T/k.pem" -out "$T/c.pem" 2>/dev/null
/usr/bin/openssl pkcs12 -export -inkey "$T/k.pem" -in "$T/c.pem" -name "$NAME" -out "$T/c.p12" -passout "pass:$PASS"
# Only codesign may use the key without asking.
security import "$T/c.p12" -k "$(security login-keychain | tr -d ' "')" -P "$PASS" -T /usr/bin/codesign
