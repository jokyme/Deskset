#!/bin/bash
# Verifies that the standalone Deskset package and app bundle contain only the documented Rainmeter
# products, dependencies, document declarations, and bundle resources.
#
#   scripts/verify-standalone-boundaries.sh [--app build/arm64/Deskset.app]
set -euo pipefail

cd "$(dirname "$0")/.."

APP_PATH=""
while [[ $# -gt 0 ]]; do
    case "$1" in
        --app) APP_PATH="${2:-}"; [[ -n "$APP_PATH" ]] || { echo "usage: $0 [--app PATH]" >&2; exit 2; }; shift 2 ;;
        -h|--help) sed -n '2,6p' "$0"; exit 0 ;;
        *) echo "unknown option: $1" >&2; exit 2 ;;
    esac
done

TMP_DIR="$(mktemp -d)"
trap 'rm -rf "$TMP_DIR"' EXIT

PACKAGE_JSON="$TMP_DIR/package.json"
swift package dump-package > "$PACKAGE_JSON"

if [[ -n "$APP_PATH" ]]; then
    PLIST_PATH="$APP_PATH/Contents/Info.plist"
else
    PLIST_PATH="$TMP_DIR/Info.plist"
    bash scripts/build-app.sh --plist "$PLIST_PATH"
fi

python3 - "$PACKAGE_JSON" "$PLIST_PATH" "$APP_PATH" <<'PY'
import json
import os
import plistlib
import sys

package_json_path, plist_path, app_path = sys.argv[1], sys.argv[2], sys.argv[3]

# 1. SwiftPM manifest verification
with open(package_json_path, "r", encoding="utf-8") as f:
    pkg = json.load(f)

deps = pkg.get("dependencies", [])
assert deps == [], f"Standalone Deskset must have no external SwiftPM dependencies; found: {deps}"

allowed_products = {"Deskset", "DesksetSelfTest", "DesksetCore", "DesksetDraw", "DesksetRender"}
allowed_libraries = {"DesksetCore", "DesksetDraw", "DesksetRender"}
products = pkg.get("products", [])
product_names = {p["name"] for p in products}
assert product_names == allowed_products, (
    f"Unexpected SwiftPM products: got {sorted(product_names)}, expected {sorted(allowed_products)}"
)

library_names = {p["name"] for p in products if "library" in p.get("type", {})}
assert library_names == allowed_libraries, (
    f"Unexpected SwiftPM library products: got {sorted(library_names)}, expected {sorted(allowed_libraries)}"
)

macos_platforms = [p for p in pkg.get("platforms", []) if p.get("platformName") == "macos"]
assert macos_platforms and macos_platforms[0].get("version") == "13.0", (
    f"Expected macOS 13.0 platform floor, found: {pkg.get('platforms')}"
)

# 2. Info.plist verification
with open(plist_path, "rb") as f:
    plist = plistlib.load(f)

assert plist.get("CFBundleIdentifier") == "app.deskset.Deskset", (
    f"Unexpected CFBundleIdentifier: {plist.get('CFBundleIdentifier')}"
)
assert plist.get("LSMinimumSystemVersion") == "13.0", (
    f"Unexpected LSMinimumSystemVersion: {plist.get('LSMinimumSystemVersion')}"
)

url_types = plist.get("CFBundleURLTypes") or []
assert url_types == [], f"Standalone Deskset must not declare custom URL schemes; found: {url_types}"

exported_utis = plist.get("UTExportedTypeDeclarations") or []
assert exported_utis == [], f"Unexpected UTExportedTypeDeclarations: {exported_utis}"

allowed_doc_types = {"app.deskset.rmskin", "com.pkware.zip-archive", "public.folder"}
doc_types = set()
for entry in plist.get("CFBundleDocumentTypes") or []:
    for content_type in entry.get("LSItemContentTypes") or []:
        doc_types.add(content_type)
assert doc_types == allowed_doc_types, (
    f"Unexpected CFBundleDocumentTypes content types: got {sorted(doc_types)}, expected {sorted(allowed_doc_types)}"
)

allowed_imported_utis = {"app.deskset.rmskin"}
allowed_extensions = {"rmskin"}
imported_utis = set()
imported_extensions = set()
for entry in plist.get("UTImportedTypeDeclarations") or []:
    imported_utis.add(entry.get("UTTypeIdentifier"))
    tags = entry.get("UTTypeTagSpecification") or {}
    for ext in tags.get("public.filename-extension") or []:
        imported_extensions.add(ext)
assert imported_utis == allowed_imported_utis, (
    f"Unexpected UTImportedTypeDeclarations: got {sorted(imported_utis)}, expected {sorted(allowed_imported_utis)}"
)
assert imported_extensions == allowed_extensions, (
    f"Unexpected imported filename extensions: got {sorted(imported_extensions)}, expected {sorted(allowed_extensions)}"
)

# 3. Optional .app bundle layout and resource allowlist verification
if app_path:
    contents_dir = os.path.join(app_path, "Contents")
    assert os.path.isdir(contents_dir), f"Missing Contents directory in {app_path}"

    allowed_contents_entries = {"CodeResources", "Info.plist", "MacOS", "Resources", "_CodeSignature"}
    actual_contents_entries = set(os.listdir(contents_dir))
    unexpected_contents = actual_contents_entries - allowed_contents_entries
    assert not unexpected_contents, (
        f"Unexpected entries under {contents_dir}: {sorted(unexpected_contents)}"
    )

    macos_entries = set(os.listdir(os.path.join(contents_dir, "MacOS")))
    assert macos_entries == {"Deskset"}, f"Unexpected executables in Contents/MacOS: {sorted(macos_entries)}"

    resources_dir = os.path.join(contents_dir, "Resources")
    resources_entries = set(os.listdir(resources_dir))
    required_resources = {
        "Credits.html",
        "DefaultSkins",
        "Deskset.icns",
        "LICENSE.txt",
        "Places",
        "THIRD_PARTY_NOTICES.txt",
    }
    missing_resources = required_resources - resources_entries
    assert not missing_resources, f"Missing required bundle resources: {sorted(missing_resources)}"

    unexpected_resources = {
        entry for entry in resources_entries
        if entry not in required_resources and not entry.endswith(".lproj")
    }
    assert not unexpected_resources, (
        f"Unexpected entries in Contents/Resources: {sorted(unexpected_resources)}"
    )

    lproj_count = sum(1 for entry in resources_entries if entry.endswith(".lproj"))
    assert lproj_count >= 1, "Expected at least one localization bundle in Contents/Resources"

print("PASS: standalone Deskset manifest, Info.plist" + (" and app bundle" if app_path else "") + " match allowlist")
PY
