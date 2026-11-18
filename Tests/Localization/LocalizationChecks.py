"""Run with: python3 Tests/Localization/LocalizationChecks.py [--bundle /path/to/BookPizza.app]"""

import argparse
import json
import plistlib
import re
from pathlib import Path


ROOT = Path(__file__).resolve().parents[2]
RESOURCES = ROOT / "BookPizza/Resources"
FORMAT = re.compile(
    r"%(?:(\d+)\$)?[-+ #0]*(?:\d+)?(?:\.\d+)?((?:hh|ll|l|L|z|t|j)?[@diuoxXfFeEgGaAcCsSp%])"
)


def unique_object(pairs):
    result = {}
    for key, value in pairs:
        assert key not in result, f"Duplicate JSON key: {key!r}"
        result[key] = value
    return result


def arguments(text):
    # 영어 어순에 맞춘 %2$@ 등도 원래 인수 번호·형식과 비교한다.
    result = {}
    next_index = 1
    for match in FORMAT.finditer(text):
        position, kind = match.groups()
        if kind == "%":
            continue
        index = int(position) if position else next_index
        if not position:
            next_index += 1
        assert index not in result or result[index] == kind, text
        result[index] = kind
    return result


def units(localization):
    if "stringUnit" in localization:
        return [localization["stringUnit"]]
    return [
        unit
        for variants in localization["variations"].values()
        for variant in variants.values()
        for unit in units(variant)
    ]


def check_catalog(name):
    catalog = json.loads(
        (RESOURCES / name).read_text(), object_pairs_hook=unique_object
    )
    assert catalog["sourceLanguage"] == "ko", name
    assert catalog["strings"], name
    for key, entry in catalog["strings"].items():
        texts = {}
        for language in ("ko", "en"):
            texts[language] = []
            for unit in units(entry["localizations"][language]):
                assert unit["state"] == "translated", (name, key, language)
                assert unit["value"].strip(), (name, key, language)
                texts[language].append(unit["value"])
        expected_arguments = arguments(texts["ko"][0])
        for text in texts["ko"] + texts["en"]:
            assert arguments(text) == expected_arguments, (name, key, texts)
        for text in texts["en"]:
            assert not re.search(r"[가-힣]", text), (name, key, text)
    print(f"PASS: {name}: {len(catalog['strings'])} bilingual entries and argument types")
    return catalog


ui = check_catalog("Localizable.xcstrings")
permissions = check_catalog("InfoPlist.xcstrings")
voice_over = check_catalog("VoiceOver.xcstrings")
assert set(permissions["strings"]) == {
    "NSMicrophoneUsageDescription",
    "NSMotionUsageDescription",
    "NSSpeechRecognitionUsageDescription",
}
assert ui["strings"]["취소"]["localizations"]["en"]["stringUnit"]["value"] == "Cancel"
assert ui["strings"]["전체"]["localizations"]["en"]["stringUnit"]["value"] == "All"
project = (ROOT / "BookPizza.xcodeproj/project.pbxproj").read_text()
regions = re.search(r"knownRegions = \((.*?)\);", project, re.DOTALL).group(1)
assert re.search(r"\ben\b", regions) and re.search(r"\bko\b", regions)
print("PASS: shared labels and supported languages")

parser = argparse.ArgumentParser()
parser.add_argument("--bundle", type=Path)
options = parser.parse_args()
if options.bundle:
    for filename, catalog in (
        ("Localizable", ui),
        ("InfoPlist", permissions),
        ("VoiceOver", voice_over),
    ):
        for language in ("ko", "en"):
            path = options.bundle / f"{language}.lproj" / f"{filename}.strings"
            compiled = plistlib.loads(path.read_bytes())
            plural_path = path.with_suffix(".stringsdict")
            plurals = plistlib.loads(plural_path.read_bytes()) if plural_path.exists() else {}
            for key, entry in catalog["strings"].items():
                localization = entry["localizations"][language]
                if "stringUnit" in localization:
                    expected = localization["stringUnit"]["value"]
                    assert compiled.get(key) == expected, (path, key, compiled.get(key), expected)
                else:
                    variants = localization["variations"]["plural"]
                    compiled_variants = next(
                        value for value in plurals[key].values()
                        if isinstance(value, dict)
                    )
                    for form, variant in variants.items():
                        assert compiled_variants[form] == variant["stringUnit"]["value"], (path, key, form)
    print("PASS: compiled app includes all Korean and English UI, permission and VoiceOver strings")
