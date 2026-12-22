#!/usr/bin/env python3
"""Fail if AppVersion.swift and Info.plist disagree; releases read one, macOS the other."""

import plistlib
import re
import sys
from pathlib import Path

SOURCE = Path(__file__).resolve().parents[1] / "Sources" / "RawComp"


def main() -> int:
    swift = (SOURCE / "AppVersion.swift").read_text(encoding="utf-8")
    plist = plistlib.loads((SOURCE / "Info.plist").read_bytes())
    problems = []

    for name, key in (("marketingVersion", "CFBundleShortVersionString"), ("buildNumber", "CFBundleVersion")):
        match = re.search(rf'{name} = "([^"]+)"', swift)
        value = match[1] if match else None
        if value is None or value != plist.get(key):
            problems.append(f"{name} is {value!r} in AppVersion.swift, but {key} is {plist.get(key)!r} in Info.plist")

    if problems:
        print("\n".join(f"FAIL: {problem}" for problem in problems))
        return 1

    print("OK: both version files agree.")
    return 0


if __name__ == "__main__":
    sys.exit(main())
