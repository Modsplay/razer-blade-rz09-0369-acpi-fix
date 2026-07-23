#!/usr/bin/env python3
"""Patch the RZ09-0369 DSDT for Linux ACPI SystemCMOS resume errors."""
from __future__ import annotations

import argparse
import re
import sys
from pathlib import Path

TARGET_CALL = r"\_SB.PCI0.LPCB.EC0.RTEC ()"
COMMENT = """// Disabled by rz09-0369-acpi-fix: Linux has no SystemCMOS handler
        // for VRTC here. RTEC only refreshes firmware RTC shadow values and
        // otherwise aborts RWAK/_WAK with AE_NOT_EXIST during S3 resume."""


def extract_method(source: str, method_name: str) -> tuple[int, int, str]:
    match = re.search(rf"\bMethod\s*\(\s*{re.escape(method_name)}\s*,", source)
    if not match:
        raise ValueError(f"Method {method_name} was not found")
    start = match.start()
    brace_start = source.find("{", match.end())
    if brace_start < 0:
        raise ValueError(f"Opening brace for {method_name} was not found")
    depth = 0
    for index in range(brace_start, len(source)):
        char = source[index]
        if char == "{":
            depth += 1
        elif char == "}":
            depth -= 1
            if depth == 0:
                return start, index + 1, source[start : index + 1]
    raise ValueError(f"Closing brace for {method_name} was not found")


def remove_duplicate_simple_cases(method_text: str, method_name: str) -> tuple[str, list[str]]:
    """Remove duplicate simple Case blocks emitted by the vendor DSDT.

    This is intentionally limited to ECRD and ECWT and to case bodies without
    nested braces. It exists only to make the vendor source recompilable by iasl.
    """
    case_pattern = re.compile(
        r"(?P<indent>^[ \t]*)Case\s*\(\s*(?P<value>[^)]+?)\s*\)\s*"
        r"\{\s*(?P<body>[^{}]*)\}",
        re.MULTILINE,
    )
    seen: set[str] = set()
    removed: list[str] = []

    def replacement(match: re.Match[str]) -> str:
        value = re.sub(r"\s+", "", match.group("value"))
        if value in seen:
            removed.append(value)
            return ""
        seen.add(value)
        return match.group(0)

    return case_pattern.sub(replacement, method_text), removed


def bump_oem_revision(source: str) -> tuple[str, int, int]:
    pattern = re.compile(
        r'(DefinitionBlock\s*\(\s*""\s*,\s*"DSDT"\s*,\s*\d+\s*,\s*'
        r'"[^"]{1,6}"\s*,\s*"[^"]{1,8}"\s*,\s*)'
        r'(0x[0-9A-Fa-f]+|\d+)(\s*\))'
    )
    match = pattern.search(source)
    if not match:
        raise ValueError("DSDT DefinitionBlock header was not found")
    old = int(match.group(2), 0)
    if old >= 0xFFFFFFFF:
        raise ValueError("OEM revision cannot be incremented")
    new = old + 1
    updated = source[: match.start()] + match.group(1) + f"0x{new:08X}" + match.group(3) + source[match.end() :]
    return updated, old, new


def patch(source: str) -> tuple[str, dict[str, object]]:
    count = source.count(TARGET_CALL)
    if count != 1:
        raise ValueError(f"Expected exactly one RWAK RTEC call, found {count}")
    source = source.replace(TARGET_CALL, COMMENT, 1)

    deduped: dict[str, list[str]] = {}
    for method_name in ("ECRD", "ECWT"):
        start, end, method = extract_method(source, method_name)
        patched_method, removed = remove_duplicate_simple_cases(method, method_name)
        if not removed:
            raise ValueError(f"Expected duplicate Case values in {method_name}, found none")
        source = source[:start] + patched_method + source[end:]
        deduped[method_name] = removed

    source, old_revision, new_revision = bump_oem_revision(source)
    return source, {
        "old_revision": old_revision,
        "new_revision": new_revision,
        "deduped": deduped,
    }


def main() -> int:
    parser = argparse.ArgumentParser()
    parser.add_argument("input", type=Path)
    parser.add_argument("output", type=Path)
    args = parser.parse_args()

    try:
        original = args.input.read_text(encoding="utf-8")
        patched, details = patch(original)
        args.output.write_text(patched, encoding="utf-8")
    except (OSError, UnicodeError, ValueError) as exc:
        print(f"error: {exc}", file=sys.stderr)
        return 1

    print(f"Patched: {args.output}")
    print(f"OEM revision: 0x{details['old_revision']:08X} -> 0x{details['new_revision']:08X}")
    for method, values in details["deduped"].items():
        print(f"{method}: removed duplicate cases: {', '.join(values)}")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
