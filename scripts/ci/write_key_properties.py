#!/usr/bin/env python3
"""Write android/key.properties from env (TAS-442) with java.util.Properties escaping.

Properties.load(InputStream) reads ISO-8859-1 and treats backslashes, leading
whitespace and line breaks specially, so raw `echo key=$VALUE` can change a
password. Values are read from the environment and are never printed.

Usage: STORE_PASSWORD=.. KEY_PASSWORD=.. KEY_ALIAS=.. write_key_properties.py <out> <storeFile>
"""
import os
import sys


def escape_value(value: str) -> str:
    out = []
    for i, ch in enumerate(value):
        if ch == "\\":
            out.append("\\\\")
        elif ch == "\n":
            out.append("\\n")
        elif ch == "\r":
            out.append("\\r")
        elif ch == "\t":
            out.append("\\t")
        elif ch == "\f":
            out.append("\\f")
        elif ch == " " and i == 0:
            out.append("\\ ")
        elif 0x20 <= ord(ch) < 0x7F:
            out.append(ch)
        else:
            # \uXXXX, as UTF-16 code units (surrogate pairs above the BMP).
            data = ch.encode("utf-16-be")
            for j in range(0, len(data), 2):
                out.append("\\u%04x" % int.from_bytes(data[j:j + 2], "big"))
    return "".join(out)


def main() -> int:
    if len(sys.argv) != 3:
        print(__doc__, file=sys.stderr)
        return 2
    out_path, store_file = sys.argv[1], sys.argv[2]
    values = {}
    for prop, env in (("storePassword", "STORE_PASSWORD"),
                      ("keyPassword", "KEY_PASSWORD"),
                      ("keyAlias", "KEY_ALIAS")):
        v = os.environ.get(env, "")
        if not v:
            print(f"::error::{env} secret is empty", file=sys.stderr)
            return 1
        values[prop] = v
    values["storeFile"] = store_file
    fd = os.open(out_path, os.O_WRONLY | os.O_CREAT | os.O_TRUNC, 0o600)
    with os.fdopen(fd, "w", encoding="ascii") as f:
        for k, v in values.items():
            f.write(f"{k}={escape_value(v)}\n")
    return 0


if __name__ == "__main__":
    sys.exit(main())
