"""Comprueba el IPA de CI antes de la refirma. No verifica el certificado."""
import hashlib
import plistlib
import struct
import sys
import zipfile
from pathlib import Path

path = Path(sys.argv[1] if len(sys.argv) > 1 else "build/LavOS.ipa")
prefix = "Payload/LavOS.app/"
with zipfile.ZipFile(path) as archive:
    if archive.testzip() is not None:
        raise SystemExit("CRC incorrecto")
    files = archive.namelist()
    if len(files) != len(set(files)) or any(".." in f.split("/") or
            (f != "Payload/" and not f.startswith(prefix)) for f in files):
        raise SystemExit("Estructura inesperada")
    if any(f.endswith((".p12", ".mobileprovision", ".pem")) for f in files):
        raise SystemExit("Material de firma inesperado")
    info = plistlib.loads(archive.read(prefix + "Info.plist"))
    expected = Path(__file__).resolve().parents[1] / "App" / "Info.plist"
    icons = info.get("CFBundleIcons", {}).get("CFBundlePrimaryIcon", {})
    if icons.get("CFBundleIconName") != "AppIcon" or not archive.read(prefix + "Assets.car"):
        raise SystemExit("Falta el icono principal compilado")
    print("AppIcon OK", icons.get("CFBundleIconFiles", []))
    for key, value in plistlib.loads(expected.read_bytes()).items():
        if info.get(key) != value:
            raise SystemExit(f"El manifiesto difiere en {key}")
    if not info.get("DTXcode") or info.get("DTPlatformName") != "iphoneos":
        raise SystemExit("Faltan metadatos de Xcode para el dispositivo")
    if archive.read(prefix + "PkgInfo") != b"APPL????" or info.get("UIRequiredDeviceCapabilities") != ["arm64"]:
        raise SystemExit("Revisar tipo de aplicación y requisitos de hardware")
    if "ALTBundleIdentifier" in info or "CFBundleURLTypes" in info:
        raise SystemExit("Metadatos de instalación inesperados antes de firmar")
    if any(key.startswith("NS") and key.endswith("UsageDescription") for key in info):
        raise SystemExit("Revisar permisos nuevos en el paquete")
    print("Xcode", info["DTXcode"], info.get("DTSDKName"), "build", info["CFBundleVersion"])
    binary = archive.read(prefix + info["CFBundleExecutable"])
    magic, cpu, _, kind = struct.unpack_from("<4I", binary)
    if (magic, cpu, kind) != (0xfeedfacf, 0x0100000c, 2):
        raise SystemExit("Se esperaba un ejecutable Mach-O arm64")
    offset = 32
    platforms = []
    for _ in range(struct.unpack_from("<I", binary, 16)[0]):
        command, size = struct.unpack_from("<II", binary, offset)
        if size < 8 or offset + size > len(binary):
            raise SystemExit("Comando Mach-O no válido")
        if command == 0x32:  # LC_BUILD_VERSION
            platforms.append(struct.unpack_from("<II", binary, offset + 8))
        offset += size
    if platforms != [(2, 26 << 16)]:
        raise SystemExit("Se esperaba iOS físico con mínimo 26.0")
    if not archive.read(prefix + "_CodeSignature/CodeResources"):
        raise SystemExit("Faltan recursos de firma")
    print(info["CFBundleIdentifier"], info["CFBundleShortVersionString"], len(binary), "bytes arm64")
print("SHA256", hashlib.sha256(path.read_bytes()).hexdigest())
