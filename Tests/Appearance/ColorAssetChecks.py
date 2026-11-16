"""Check the actual RGBA values emitted by Xcode, including alpha and Dark variants.

Run with: DEVELOPER_DIR=/Applications/Xcode.app/Contents/Developer python3 Tests/Appearance/ColorAssetChecks.py
"""
import json
from pathlib import Path
import shutil
import subprocess
import tempfile

ROOT = Path(__file__).resolve().parents[2]
SOURCE = ROOT / "BookPizza/Assets.xcassets/color-semantic"

with tempfile.TemporaryDirectory(prefix="bookpizza-colors-") as temporary:
    folder = Path(temporary)
    catalog = folder / "Check.xcassets"
    catalog.mkdir()
    (catalog / "Contents.json").write_text('{"info":{"author":"xcode","version":1}}')
    shutil.copytree(SOURCE, catalog / "color-semantic")
    output = folder / "compiled"
    output.mkdir()
    subprocess.run([
        "xcrun", "actool", str(catalog), "--compile", str(output),
        "--platform", "iphonesimulator", "--minimum-deployment-target", "18.0",
        "--target-device", "iphone", "--target-device", "ipad",
    ], check=True, capture_output=True)
    compiled = json.loads(subprocess.check_output(["/usr/bin/assetutil", "-I", str(output / "Assets.car")]))
    actual = {(v["Name"], v.get("Appearance", "")): v["Color components"]
              for v in compiled if v.get("AssetType") == "Color"}
    count = 0
    for path in SOURCE.glob("**/*.colorset/Contents.json"):
        name = "color-semantic/" + path.parent.stem
        for entry in json.loads(path.read_text())["colors"]:
            dark = {"appearance": "luminosity", "value": "dark"} in entry.get("appearances", [])
            key = (name, "UIAppearanceDark" if dark else "")
            components = entry["color"]["components"]
            expected = [float(components[c]) for c in ("red", "green", "blue", "alpha")]
            assert key in actual, f"Missing compiled color: {key}"
            assert all(abs(a - b) < 1e-6 for a, b in zip(expected, actual[key])), (
                f"{key}: expected {expected}, compiled {actual[key]} — use decimal strings such as 1.000000000"
            )
            count += 1
    print(f"PASS: {count} compiled color variants match their intended RGBA values.")
