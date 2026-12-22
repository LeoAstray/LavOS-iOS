"""Compara los IPA propios de LavOS sin extraer archivos ni mostrar identificadores de firma."""
import argparse
import hashlib
import plistlib
import struct
import zipfile
from pathlib import Path

PREFIX = "Payload/LavOS.app/"
IDENTITY = ("CFBundleIdentifier", "CFBundleExecutable", "CFBundlePackageType",
            "MinimumOSVersion", "UIDeviceFamily", "CFBundleSupportedPlatforms",
            "UIApplicationSceneManifest")
LOAD_DYLIBS = {0xC, 0x80000018, 0x8000001F, 0x80000023}


def inspect_binary(data):
    magic, cpu, _, kind, count, length = struct.unpack_from("<6I", data)
    if (magic, cpu, kind) != (0xFEEDFACF, 0x0100000C, 2):
        raise ValueError("Se requiere Mach-O arm64 ejecutable")
    offset, end = 32, 32 + length
    libraries, versions = set(), []
    for _ in range(count):
        command, size = struct.unpack_from("<II", data, offset)
        if size < 8 or offset + size > end or end > len(data):
            raise ValueError("Cabecera Mach-O inconsistente")
        if command in LOAD_DYLIBS:
            start = struct.unpack_from("<I", data, offset + 8)[0]
            if not 24 <= start < size:
                raise ValueError("Nombre de biblioteca fuera del comando")
            name = data[offset + start:offset + size].split(b"\0", 1)[0].decode()
            libraries.add(name)
        if command == 0x32:
            versions.append(struct.unpack_from("<III", data, offset + 8))
        offset += size
    if offset != end or len(versions) != 1 or versions[0][0] != 2:
        raise ValueError("Destino iOS no reconocido")
    return versions[0], libraries


def inspect_ipa(path):
    with zipfile.ZipFile(path) as archive:
        if archive.testzip() or len(set(archive.namelist())) != len(archive.namelist()):
            raise ValueError("Archivo corrupto o rutas duplicadas")
        info = plistlib.loads(archive.read(PREFIX + "Info.plist"))
        binary = archive.read(PREFIX + "LavOS")
        files = {f.filename for f in archive.infolist() if not f.is_dir()}
        version, libs = inspect_binary(binary)
    if any(key not in info for key in IDENTITY):
        raise ValueError("Falta un campo de identidad")
    print(f"{info['CFBundleShortVersionString']} ({info['CFBundleVersion']}) · "
          f"{len(binary)} bytes arm64 · SDK {version[2] >> 16}.{version[2] >> 8 & 255}")
    print("SHA256", hashlib.sha256(path.read_bytes()).hexdigest())
    return info, version, files, libs


def compare(reference, candidate):
    old, target, files, libs = reference
    new, current, other_files, other_libs = candidate
    changed = {key for key in set(old) | set(new) if old.get(key) != new.get(key)}
    for label, delta in (
        ("Claves de plist modificadas", changed),
        ("Archivos añadidos", other_files - files),
        ("Archivos retirados", files - other_files),
        ("Bibliotecas añadidas", other_libs - libs),
        ("Bibliotecas retiradas", libs - other_libs),
    ):
        print(label, "·", ", ".join(sorted(delta)) or "ninguno")
    sensitive = {key for key in changed if key.endswith("UsageDescription")
                 or key in ("NSAppTransportSecurity", "UIBackgroundModes",
                            "LSApplicationQueriesSchemes", "CFBundleURLTypes")}
    # Xcode declara arm64 de forma explícita. Los dos binarios ya exigen arm64.
    requirements = new.get("UIRequiredDeviceCapabilities", [])
    if requirements not in ([], ["arm64"]):
        raise ValueError("Revisar requisitos adicionales de hardware")
    if changed.intersection(IDENTITY) or sensitive or target[:2] != current[:2]:
        raise ValueError("Revisar identidad, destino o permisos declarados en Info.plist")
    print("Identidad, destino mínimo y permisos revisados sin cambios")


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("reference", type=Path)
    parser.add_argument("candidates", type=Path, nargs="+")
    args = parser.parse_args()
    base = inspect_ipa(args.reference)
    for candidate in args.candidates:
        compare(base, inspect_ipa(candidate))
