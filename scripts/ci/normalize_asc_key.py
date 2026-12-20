#!/usr/bin/env python3
"""TAS-762: write the App Store Connect API key as a clean PKCS#8 PEM.

Reads APP_STORE_CONNECT_API_KEY_BASE64 from the environment. Accepts the .p8
itself, its base64 (with or without line breaks), a one-line PEM, a PEM with
literal "\\n", or the base64 of the DER key. Never prints the key.

Usage: normalize_asc_key.py <out.p8>
"""
import base64
import binascii
import os
import re
import sys

PEM_RE = re.compile(r"-----BEGIN [A-Z ]*PRIVATE KEY-----(.*?)-----END [A-Z ]*PRIVATE KEY-----", re.S)


def der_from_pem_text(text):
    text = text.replace("\\n", "\n").replace("\r", "")
    m = PEM_RE.search(text)
    if not m:
        return None
    return base64.b64decode(re.sub(r"[^A-Za-z0-9+/=]", "", m.group(1)))


def key_der(value, depth=0):
    value = value.strip()
    der = der_from_pem_text(value)
    if der is not None:
        return der
    try:
        raw = base64.b64decode(re.sub(r"\s", "", value), validate=True)
    except (binascii.Error, ValueError):
        return None
    if raw[:1] == b"\x30":
        return raw
    if depth < 2:
        return key_der(raw.decode("utf-8", "replace"), depth + 1)
    return None


def main():
    der = key_der(os.environ.get("APP_STORE_CONNECT_API_KEY_BASE64", ""))
    if not der:
        print("::error::APP_STORE_CONNECT_API_KEY_BASE64 is not an App Store Connect .p8 key in any known form (TAS-762).")
        return 1
    b64 = base64.b64encode(der).decode()
    lines = [b64[i:i + 64] for i in range(0, len(b64), 64)]
    with open(sys.argv[1], "w") as f:
        f.write("-----BEGIN PRIVATE KEY-----\n" + "\n".join(lines) + "\n-----END PRIVATE KEY-----\n")
    return 0


if __name__ == "__main__":
    sys.exit(main())
