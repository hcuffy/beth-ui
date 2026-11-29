#!/bin/sh
set -eu

identityName="${1:-Beth Dev}"
if security find-identity -v -p codesigning | grep -qF "\"$identityName\""; then
  echo "Signing identity \"$identityName\" already exists."
  exit 0
fi

workDirectory=$(mktemp -d)
trap 'rm -rf "$workDirectory"' EXIT
umask 077

cat > "$workDirectory/certificate.conf" <<CONF
[req]
distinguished_name = name
x509_extensions = extensions
prompt = no
[name]
CN = $identityName
[extensions]
basicConstraints = critical, CA:false
keyUsage = critical, digitalSignature
extendedKeyUsage = critical, codeSigning
CONF

openssl req -x509 -newkey rsa:3072 -sha256 -days 3650 -nodes \
  -config "$workDirectory/certificate.conf" \
  -keyout "$workDirectory/key.pem" -out "$workDirectory/certificate.pem" 2>/dev/null
exportPassword=$(openssl rand -hex 16)
openssl pkcs12 -export -legacy -inkey "$workDirectory/key.pem" -in "$workDirectory/certificate.pem" \
  -name "$identityName" -out "$workDirectory/identity.p12" -passout "pass:$exportPassword" 2>/dev/null \
  || openssl pkcs12 -export -inkey "$workDirectory/key.pem" -in "$workDirectory/certificate.pem" \
    -name "$identityName" -out "$workDirectory/identity.p12" -passout "pass:$exportPassword"

loginKeychain=$(security default-keychain -d user | tr -d ' "')
security import "$workDirectory/identity.p12" -k "$loginKeychain" -P "$exportPassword" -T /usr/bin/codesign
echo "macOS now asks for your password to trust the certificate for code signing."
security add-trusted-cert -r trustRoot -p codeSign -k "$loginKeychain" "$workDirectory/certificate.pem"

security find-identity -v -p codesigning | grep -F "\"$identityName\""
echo "Created \"$identityName\". make app and make install now sign with it, so macOS keeps calendar and Keychain grants across rebuilds."
