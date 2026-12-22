"""Validaciones locales sin paquetes externos. Ejecutar con Python 3.8+."""
import json
import struct
import plistlib
from pathlib import Path

root = Path(__file__).resolve().parents[1]


def read(path):
    return (root / path).read_text(encoding="utf-8")


def require(ok, message):
    if not ok:
        raise SystemExit(message)


info = plistlib.loads((root / "App/Info.plist").read_bytes())
catalog = root / "App/Assets.xcassets/AppIcon.appiconset"
icon = json.loads((catalog / "Contents.json").read_text(encoding="utf-8"))["images"][0]
png = (catalog / icon["filename"]).read_bytes()
require(icon["size"] == "1024x1024" and png[:8] == b"\x89PNG\r\n\x1a\n" and
        struct.unpack(">IIBB", png[16:26]) == (1024, 1024, 8, 2), "Se espera un icono RGB de 1024 px")
require(info["MinimumOSVersion"] == "26.0", "Revisar SDK mínimo")
require("NSAppTransportSecurity" not in info, "Revisar excepciones de transporte")
scenes = info["UIApplicationSceneManifest"]["UISceneConfigurations"]
for role, delegate in [("Application", "PhoneScene"), ("ExternalDisplayNonInteractive", "DisplayScene")]:
    config = scenes["UIWindowSceneSessionRole" + role][0]
    require(config["UISceneDelegateClassName"] == "LavOS." + delegate, role)
    require("class " + delegate + ":" in read("App/Scenes.swift"), delegate)

print("OK: manifiesto, icono y escenas")
