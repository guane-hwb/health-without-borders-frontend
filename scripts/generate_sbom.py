#!/usr/bin/env python3
"""Write the CycloneDX 1.6 SBOM of the packages that ship in the app.

Run it from the repository root after `flutter pub get`:

    python3 scripts/generate_sbom.py --output sbom.cdx.json [--version 1.3.0+14] [--strict]

It lists the packages the app needs at run time: those reachable from the
`dependencies` of pubspec.yaml. `dev_dependencies` (flutter_test, mocktail...)
and what only they pull in are left out, since they do not ship in the app.
For each package it records:

- name, version and package URL (pkg:pub/...);
- the SHA-256 of the archive pinned in pubspec.lock;
- the licenses found in the LICENSE file of that exact version, in the local
  pub cache or the Flutter SDK. A file that bundles several licenses gives an
  "AND" expression; a file with no known license text gives none, and the
  script names the package on stderr. With --strict it then exits with 1, so
  CI flags a new dependency whose license has to be reviewed by hand.

It also writes the dependency graph. The output has no timestamp, so the same
lockfile and SDK give the same file. Standard library only.
"""

import argparse
import json
import re
import subprocess
import sys
from pathlib import Path
from urllib.parse import unquote, urlparse

PACKAGE_CONFIG = Path(".dart_tool/package_config.json")
LOCKFILE = Path("pubspec.lock")
LICENSE_FILES = ("LICENSE", "LICENSE.md", "LICENSE.txt", "COPYING")

# Text that identifies each license in a LICENSE file.
LICENSE_PATTERNS = [
    ("Apache-2.0", re.compile(r"Apache License,?\s+Version 2\.0", re.I)),
    ("MPL-2.0", re.compile(r"Mozilla Public License,?\s+(Version|v\.)\s*2\.0", re.I)),
    ("MIT", re.compile(r"Permission is hereby granted, free of charge", re.I)),
    ("ISC", re.compile(r"Permission to use, copy, modify, and/or distribute this software for any", re.I)),
    ("Zlib", re.compile(r"This software is provided 'as-is', without any express or implied", re.I)),
    ("Unlicense", re.compile(r"This is free and unencumbered software released into the public domain", re.I)),
]
BSD_TEXT = re.compile(r"Redistribution and use in source and binary forms", re.I)
BSD_THIRD_CLAUSE = re.compile(r"Neither\s+the\s+name|names\s+of\s+its\s+contributors", re.I)


def detect_licenses(text: str) -> list[str]:
    """SPDX ids of the licenses whose text appears in a LICENSE file."""
    found = {spdx for spdx, pattern in LICENSE_PATTERNS if pattern.search(text)}
    if BSD_TEXT.search(text):
        found.add("BSD-3-Clause" if BSD_THIRD_CLAUSE.search(text) else "BSD-2-Clause")
    return sorted(found)


def read_license(root: Path) -> list[str]:
    for name in LICENSE_FILES:
        path = root / name
        if path.is_file():
            return detect_licenses(path.read_text(encoding="utf-8", errors="replace"))
    return []


def lock_hashes(lockfile: str) -> dict[str, str]:
    """name -> sha256 of every hosted package in pubspec.lock."""
    hashes = {}
    for block in re.split(r"\n(?=  \S)", lockfile):
        name = re.match(r"\s*([A-Za-z0-9_]+):", block)
        sha = re.search(r'sha256:\s*"?([0-9a-f]{64})"?', block)
        if name and sha:
            hashes[name.group(1)] = sha.group(1)
    return hashes


def runtime_packages(deps: dict) -> list[dict]:
    """Packages reachable from the root's non-dev dependencies, by name."""
    by_name = {p["name"]: p for p in deps["packages"]}
    root = by_name[deps["root"]]
    seen: set[str] = set()
    pending = list(root["directDependencies"])
    while pending:
        name = pending.pop()
        if name in seen:
            continue
        seen.add(name)
        pending.extend(by_name[name]["dependencies"])
    return [by_name[name] for name in sorted(seen)]


def main() -> int:
    parser = argparse.ArgumentParser(description=__doc__.splitlines()[0])
    parser.add_argument("--output", default="sbom.cdx.json")
    parser.add_argument("--version", help="App version (default: the one in pubspec.yaml)")
    parser.add_argument(
        "--strict", action="store_true", help="Fail if a package has no recognized license"
    )
    args = parser.parse_args()

    deps = json.loads(
        subprocess.run(
            ["flutter", "pub", "deps", "--json"], check=True, capture_output=True, text=True
        ).stdout
    )
    config = json.loads(PACKAGE_CONFIG.read_text(encoding="utf-8"))
    roots = {
        p["name"]: (PACKAGE_CONFIG.parent / unquote(urlparse(p["rootUri"]).path)).resolve()
        if not p["rootUri"].startswith("file:")
        else Path(unquote(urlparse(p["rootUri"]).path))
        for p in config["packages"]
    }
    flutter_version = config.get("flutterVersion", "unknown")
    flutter_root = Path(unquote(urlparse(config.get("flutterRoot", "")).path))
    hashes = lock_hashes(LOCKFILE.read_text(encoding="utf-8"))

    root = next(p for p in deps["packages"] if p["kind"] == "root")
    packages = runtime_packages(deps)
    refs: dict[str, str] = {}
    components = []
    unknown = []

    for package in packages:
        name = package["name"]
        component: dict = {"type": "library", "name": name}
        if package["source"] == "sdk":
            # Part of the Flutter SDK, not published on pub.dev: its version is the SDK's.
            version = flutter_version
            ref = f"flutter-sdk:{name}@{version}"
            component["properties"] = [{"name": "pub:source", "value": "sdk"}]
            component["externalReferences"] = [
                {"type": "vcs", "url": "https://github.com/flutter/flutter"}
            ]
        else:
            version = package["version"]
            ref = f"pkg:pub/{name}@{version}"
            component["purl"] = ref
            component["externalReferences"] = [
                {"type": "distribution", "url": f"https://pub.dev/packages/{name}/versions/{version}"}
            ]
            if name in hashes:
                component["hashes"] = [{"alg": "SHA-256", "content": hashes[name]}]
        component["bom-ref"] = ref
        component["version"] = version

        licenses = read_license(roots[name]) if name in roots else []
        if not licenses and package["source"] == "sdk":
            # SDK packages without their own file are under the SDK's LICENSE.
            licenses = read_license(flutter_root)
        if len(licenses) == 1:
            component["licenses"] = [{"license": {"id": licenses[0], "acknowledgement": "declared"}}]
        elif licenses:
            component["licenses"] = [
                {"expression": " AND ".join(licenses), "acknowledgement": "declared"}
            ]
        else:
            unknown.append(name)

        refs[name] = ref
        components.append(component)

    app_version = args.version or root["version"]
    app_ref = f"pkg:pub/{root['name']}@{app_version}"
    bom = {
        "bomFormat": "CycloneDX",
        "specVersion": "1.6",
        "version": 1,
        "metadata": {
            "component": {
                "type": "application",
                "bom-ref": app_ref,
                "name": root["name"],
                "version": app_version,
                "licenses": [{"license": {"id": "MIT", "acknowledgement": "declared"}}],
                "supplier": {"name": "guane emerging technologies"},
            },
            "properties": [{"name": "flutter:version", "value": flutter_version}],
        },
        "components": components,
        "dependencies": [{"ref": app_ref, "dependsOn": sorted(refs[n] for n in root["directDependencies"])}]
        + [
            {"ref": refs[p["name"]], "dependsOn": sorted(refs[n] for n in p["dependencies"])}
            for p in packages
        ],
    }

    output = Path(args.output)
    output.parent.mkdir(parents=True, exist_ok=True)
    output.write_text(json.dumps(bom, indent=2) + "\n", encoding="utf-8")
    print(f"SBOM written to {output}: {len(components)} packages")
    if unknown:
        print(f"No license text recognized for: {', '.join(unknown)}", file=sys.stderr)
        if args.strict:
            return 1
    return 0


if __name__ == "__main__":
    sys.exit(main())
