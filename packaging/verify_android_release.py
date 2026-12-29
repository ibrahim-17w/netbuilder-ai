#!/usr/bin/env python3
"""Stamps the Android website feed from the verified, signed universal APK."""
import argparse
import hashlib
import json
from pathlib import Path
import re
import subprocess
import zipfile

MIN_PUBLISHED = 5015
PACKAGE = "com.netbuilder.net_builder"
ABIS = ("armeabi-v7a", "arm64-v8a", "x86_64")
ROOT = Path(__file__).resolve().parents[1]
SIGNER_SOURCE = ROOT / "android/app/src/main/kotlin/com/netbuilder/net_builder/VerifiedUpdates.kt"


def release_version(contents, tag, published_code):
    match = re.search(r"(?m)^version:\s*(\d{1,8}\.\d{1,8}\.\d{1,8})\+(\d{1,10})\s*$", contents)
    if not match or tag != "v" + match[1]:
        raise ValueError("Tag must equal the version in pubspec.yaml")
    code = int(match[2])
    if not MIN_PUBLISHED <= published_code < code <= 2_100_000_000:
        raise ValueError("APK versionCode must exceed the last published code (at least 5015)")
    return match[1], code


def apk_descriptor(apk, version, code, badging, certs, pinned_signer):
    package = re.search(r"(?m)^package:\s+name='([^']+)'\s+versionCode='(\d+)'\s+versionName='([^']+)'", badging)
    if not package or (package[1], int(package[2]), package[3]) != (PACKAGE, code, version):
        raise ValueError("APK package, versionName, or versionCode differs from release")
    if re.search(r"(?m)^application-debuggable\b", badging):
        raise ValueError("Release APK is debuggable")
    fingerprints = set(re.findall(r"(?mi)^Signer #\d+ certificate SHA-256 digest:[ \t]*([0-9a-f]{64})[ \t\r]*$", certs))
    if {i.lower() for i in fingerprints} != {pinned_signer.lower()}:
        raise ValueError("APK signer does not match the installed app update channel")
    with zipfile.ZipFile(apk) as archive:
        native = set(archive.namelist())
    for abi in ABIS:
        if any(f"lib/{abi}/{name}" not in native for name in ("libflutter.so", "libapp.so")):
            raise ValueError(f"Universal APK is missing the Flutter libraries for {abi}")
    size = apk.stat().st_size
    if not 0 < size <= 256 * 1024 * 1024:
        raise ValueError("APK size is outside the updater's supported limit")
    with apk.open("rb") as source:
        digest = hashlib.file_digest(source, "sha256").hexdigest()
    filename = f"NetBuilder-AI-{version}-android.apk"
    return {
        "version": version, "versionCode": code, "bytes": size, "sha256": digest,
        "downloadUrl": f"/installers/{filename}",
        "artifactPath": f"/installers/NetBuilder-AI-{version}+{code}-android.apk",
    }


def main():
    parser = argparse.ArgumentParser()
    parser.add_argument("--tag", required=True)
    parser.add_argument("--published-code", required=True, type=int)
    parser.add_argument("--apk", type=Path)
    parser.add_argument("--build-tools", type=Path)
    parser.add_argument("--output", type=Path)
    args = parser.parse_args()
    version, code = release_version((ROOT / "pubspec.yaml").read_text(encoding="utf-8"), args.tag, args.published_code)
    if args.apk is None:
        print(f"Approved source version: {version}+{code}")
        return
    if args.build_tools is None or args.output is None:
        parser.error("--apk requires --build-tools and --output")
    pinned = re.findall(r'const val SIGNER = "([0-9a-f]{64})"', SIGNER_SOURCE.read_text(encoding="utf-8"))
    if len(pinned) != 1:
        raise ValueError("Expected exactly one pinned native release signer")
    badging = subprocess.check_output([args.build_tools / "aapt", "dump", "badging", args.apk], text=True)
    certs = subprocess.check_output([args.build_tools / "apksigner", "verify", "--print-certs", args.apk], text=True)
    row = apk_descriptor(args.apk, version, code, badging, certs, pinned[0])
    args.output.write_text(json.dumps({"builds": {"android": row}}, separators=(",", ":")) + "\n", encoding="utf-8")
    print(f"Verified signed universal Android {version}+{code}; {row['bytes']} bytes.")


if __name__ == "__main__":
    main()
