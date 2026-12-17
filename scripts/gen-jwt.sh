#!/usr/bin/env bash
set -euo pipefail

# Generates a local self-signed RSA keypair, JWKS JSON, and test JWT (RS256)
# for Exercise 03 (Istio RequestAuthentication + AuthorizationPolicy) without needing Keycloak.
ROOT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
OUT_DIR="${ROOT_DIR}/.secrets/jwt"
mkdir -p "${OUT_DIR}"

ISSUER="https://sec-lab.local"
SUB="platform-engineer@sec-lab.local"
KID="sec-lab-key-1"

if [[ ! -f "${OUT_DIR}/private.pem" ]]; then
  openssl genrsa -out "${OUT_DIR}/private.pem" 2048 2>/dev/null
  openssl rsa -in "${OUT_DIR}/private.pem" -pubout -out "${OUT_DIR}/public.pem" 2>/dev/null
fi

python3 - <<PY
import base64, json, subprocess, time

def b64url(data: bytes) -> str:
    return base64.urlsafe_b64encode(data).rstrip(b"=").decode("ascii")

# Extract modulus (n) and exponent (e) from RSA public key via openssl
out = subprocess.check_output(
    ["openssl", "rsa", "-pubin", "-in", "${OUT_DIR}/public.pem", "-text", "-noout"],
    text=True,
)
mod_hex = []
in_mod = False
for line in out.splitlines():
    if line.strip().startswith("Modulus:"):
        in_mod = True
        continue
    if in_mod:
        if line.strip().startswith("Exponent:"):
            in_mod = False
            continue
        mod_hex.append(line.strip().replace(":", ""))

n_bytes = bytes.fromhex("".join(mod_hex))
if n_bytes[0] == 0:
    n_bytes = n_bytes[1:]
e_bytes = (65537).to_bytes(3, "big")

jwks = {
    "keys": [{
        "kty": "RSA",
        "use": "sig",
        "alg": "RS256",
        "kid": "${KID}",
        "n": b64url(n_bytes),
        "e": b64url(e_bytes),
    }]
}
with open("${OUT_DIR}/jwks.json", "w") as f:
    json.dump(jwks, f, indent=2)

now = int(time.time())
header = b64url(json.dumps({"alg": "RS256", "typ": "JWT", "kid": "${KID}"}).encode())
payload = b64url(json.dumps({
    "iss": "${ISSUER}",
    "sub": "${SUB}",
    "aud": "demo-app",
    "role": "security-reviewer",
    "iat": now,
    "exp": now + 86400,
}).encode())
signing_input = f"{header}.{payload}".encode()
sig = subprocess.check_output(
    ["openssl", "dgst", "-sha256", "-sign", "${OUT_DIR}/private.pem"],
    input=signing_input,
)
token = f"{header}.{payload}.{b64url(sig)}"
with open("${OUT_DIR}/token.jwt", "w") as f:
    f.write(token)
print("Generated JWKS -> ${OUT_DIR}/jwks.json")
print("Generated JWT  -> ${OUT_DIR}/token.jwt")
print("JWT_TOKEN=" + token)
PY
