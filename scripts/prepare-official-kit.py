#!/usr/bin/env python3
"""Verify and prepare the official 1.3.0 kit for injection into a Spotify 9.2.8 IPA."""
import argparse
import hashlib
import io
import json
import plistlib
import shutil
import struct
import subprocess
import sys
import zipfile
from pathlib import Path, PurePosixPath

sys.path.insert(0, str(Path(__file__).resolve().parent))
from sg_macho import dylib_loads, validate_decrypted_executable

VERSION = "1.3.0"
KIT_SHA256 = "d79893ad48f82318141a09ca8e24c719e3468fbed5ffaf9c05ae917577e8c921"
OLD_ADDONS = {"SGPerformance050.dylib", "SGPerformance051.dylib", "SGPerformance120.dylib"}
ADDON = "SGPerformance130.dylib"
# In the kit but in no load list: the core opens the one for the running iOS on its own.
UNLOADED = {"SpotifyGlassAutoMix.dylib", "SpotifyGlassAutoMix26.dylib"}


def verify_download(path, expected=KIT_SHA256):
    with open(path, "rb") as stream:
        digest = hashlib.file_digest(stream, "sha256").hexdigest()
    if digest != expected:
        raise ValueError("Official kit checksum does not match the published 1.3.0 release")


def read_host(ipa):
    with zipfile.ZipFile(ipa) as archive:
        names = archive.namelist()
        files = [name for name in names if not name.endswith("/")]
        if len(files) != len(set(files)):
            raise ValueError("IPA contains duplicate file entries")
        names = set(names)
        roots = [name for name in names
                 if len(PurePosixPath(name).parts) == 3 and name.startswith("Payload/")
                 and name.endswith(".app/Info.plist")]
        if len(roots) != 1:
            raise ValueError("IPA must contain exactly one Payload/*.app/Info.plist")
        app = roots[0][:-len("Info.plist")]
        info = plistlib.loads(archive.read(roots[0]))
        if not isinstance(info, dict):
            raise ValueError("IPA Info.plist must be a dictionary")
        executable = info.get("CFBundleExecutable", "")
        if not isinstance(executable, str) or not executable or "/" in executable or executable in (".", "..") or app + executable not in names:
            raise ValueError("IPA has no valid main executable")
        main = archive.read(app + executable)
        validate_decrypted_executable(main)
        injected = {"spotifyglass.dylib", "SpotifyGlassAppGroups.dylib", ADDON} | OLD_ADDONS | UNLOADED
        loaded = {PurePosixPath(path).name for loads in dylib_loads(main) for path in loads}
        for dylib in injected:
            if dylib in loaded or app + "Frameworks/" + dylib in names:
                raise ValueError("Use a clean decrypted Spotify IPA, without an existing spoti.pw injection")
        return app, info


def substitute(value, replacements):
    if isinstance(value, str):
        for key, replacement in replacements.items():
            value = value.replace(key, replacement)
        return value
    if isinstance(value, list):
        return [substitute(item, replacements) for item in value]
    if isinstance(value, dict):
        return {key: substitute(item, replacements) for key, item in value.items()}
    return value


def check_paths(archive, what):
    for entry in archive.infolist():
        name = PurePosixPath(entry.filename)
        if name.is_absolute() or ".." in name.parts or "\\" in entry.filename:
            raise ValueError(f"{what} contains an invalid path")


def find_icon_key(car, packs):
    """The icon pack's key is the hash of a logo in Spotify's own asset catalog, as in the official patcher."""
    logos = {pack["logo"]: pack for pack in packs}
    at = car.find(b"DWAR")
    while at >= 0:
        if at + 12 <= len(car):
            length = struct.unpack_from("<I", car, at + 8)[0]
            if length and at + 12 + length <= len(car):
                key = hashlib.sha256(memoryview(car)[at + 12:at + 12 + length]).digest()
                pack = logos.get(hashlib.sha256(key).hexdigest())
                if pack:
                    return key, pack
        at = car.find(b"DWAR", at + 1)
    return None


def open_icons(ipa, app, kit, packs):
    """Return the opened pack of alternate app icons, or None when this app's artwork does not unlock one."""
    with zipfile.ZipFile(ipa) as archive:
        if not packs or app + "Assets.car" not in archive.namelist():
            return None
        found = find_icon_key(archive.read(app + "Assets.car"), packs)
    if not found or found[1]["file"] not in kit.namelist():
        return None
    key, pack = found
    if not shutil.which("openssl"):
        raise ValueError("openssl is needed to open the app icons")
    plain = subprocess.run(["openssl", "enc", "-d", "-aes-256-ctr", "-K", key.hex(), "-iv", pack["iv"]],
                           input=kit.read(pack["file"]), stdout=subprocess.PIPE, check=True).stdout
    if hashlib.sha256(plain).hexdigest() != pack["sha256"]:
        raise ValueError("The kit's app icons are damaged")
    icons = zipfile.ZipFile(io.BytesIO(plain))
    check_paths(icons, "The icon pack")
    return icons


def prepare(ipa, kit, destination):
    app, info = read_host(ipa)
    destination = Path(destination)
    with zipfile.ZipFile(kit) as archive:
        manifest = json.loads(archive.read("kit.json"))
        if manifest.get("format") != 1 or manifest.get("version") != VERSION:
            raise ValueError("Expected official kit format 1, version 1.3.0")
        supported = manifest.get("spotifyVersions", [manifest["spotify"]])
        if info.get("CFBundleShortVersionString") not in supported:
            raise ValueError(f"This release requires Spotify {' or '.join(supported)}; IPA has {info.get('CFBundleShortVersionString', 'unknown')}")
        for key in ("CFBundleIdentifier", "CFBundleVersion", "CFBundleShortVersionString"):
            if not isinstance(info.get(key), str) or not info[key]:
                raise ValueError(f"IPA is missing {key}")
        # Check the payload before any plist templates are filled or cyan signs the binaries.
        for name, expected in manifest["integrity"].items():
            if hashlib.sha256(archive.read(name)).hexdigest() != expected:
                raise ValueError(f"Kit file checksum mismatch: {name}")
        check_paths(archive, "Kit")
        icons = open_icons(ipa, app, archive, manifest.get("icons", []))
        # The encrypted icon packs are most of the kit; nothing after this reads them.
        wanted = [entry for entry in archive.infolist() if not entry.filename.startswith("icons/")]
        archive.extractall(destination, wanted)
        # zipfile extracts bytes but does not restore Unix execute bits. Keep the extension's binary
        # executable before cyan copies and signs it, as it was in the official kit.
        for entry in wanted:
            mode = (entry.external_attr >> 16) & 0o777
            if mode and not entry.is_dir():
                (destination / entry.filename).chmod(mode)

    # Files that go into the app as they are, laid out as in the IPA.
    copy = destination / "copy" / app
    (copy / "Frameworks").mkdir(parents=True)
    for name in sorted(UNLOADED):
        source = destination / "files/Frameworks" / name
        if source.is_file():
            shutil.copy2(source, copy / "Frameworks" / name)
    if icons:
        with icons:
            for entry in icons.infolist():
                if entry.filename != "icons.json" and not entry.is_dir():
                    icons.extract(entry, copy)
            for key, values in json.loads(icons.read("icons.json")).get("infoPlist", {}).items():
                current = info.get(key)
                info[key] = {**(current if isinstance(current, dict) else {}), **values}
    elif manifest.get("icons"):
        print("note: this IPA's artwork does not unlock Chroma's alternate app icons; they are left out", file=sys.stderr)

    operations = manifest["infoPlist"]
    info.update(operations.get("set", {}))
    for key, values in operations.get("union", {}).items():
        existing = info.setdefault(key, [])
        if not isinstance(existing, list):
            raise ValueError(f"IPA's {key} must be an array")
        existing.extend(value for value in values if value not in existing)
    for key, value in operations.get("default", {}).items():
        info.setdefault(key, value)
    (destination / "host.plist").write_bytes(plistlib.dumps(info))

    replacements = {
        "HOST_BUNDLE_ID": info["CFBundleIdentifier"],
        "HOST_SHORT_VERSION": info["CFBundleShortVersionString"],
        "HOST_VERSION": info["CFBundleVersion"],
    }
    for name in manifest["templates"]:
        template = destination / "files" / name
        contents = plistlib.loads(template.read_bytes())
        template.write_bytes(plistlib.dumps(substitute(contents, replacements)))
    return app


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--verify", type=Path, metavar="KIT", help="only check a kit against the published checksum")
    parser.add_argument("ipa", type=Path, nargs="?")
    parser.add_argument("kit", type=Path, nargs="?")
    parser.add_argument("destination", type=Path, nargs="?")
    args = parser.parse_args()
    if not args.verify and not args.destination:
        parser.error("give an IPA, a kit and a destination, or --verify KIT")
    try:
        if args.verify:
            verify_download(args.verify)
            return
        verify_download(args.kit)
        print(prepare(args.ipa, args.kit, args.destination))
    except (OSError, ValueError, KeyError, zipfile.BadZipFile, subprocess.CalledProcessError) as error:
        sys.exit(str(error))


if __name__ == "__main__":
    main()
