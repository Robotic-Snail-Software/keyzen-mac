#!/bin/sh
# Builds, signs, notarizes and packages a release in dist/. Uploads the app to Apple for notarization.
#
#   SIGN_IDENTITY="Developer ID Application: <company> (<team id>)" NOTARY_PROFILE=<name> ./release.sh 1.0.0
#
# SIGN_IDENTITY  a Developer ID Application certificate in your keychain
# NOTARY_PROFILE a profile made once with: xcrun notarytool store-credentials <name>
# DRAFT=1        also uploads the result to a draft GitHub release, which stays private until you publish it
# No credentials are read from or written to this repository.
set -eu
cd "$(dirname "$0")"
fail() { echo "error: $1" >&2; exit 1; }

[ $# -eq 1 ] || fail "usage: ./release.sh <version>"
version="$1"
echo "$version" | grep -Eq '^[0-9]+\.[0-9]+(\.[0-9]+)?$' || fail "version must look like 1.0 or 1.0.0"
: "${SIGN_IDENTITY:?set SIGN_IDENTITY}" "${NOTARY_PROFILE:?set NOTARY_PROFILE}"
case "$SIGN_IDENTITY" in "Developer ID Application:"*) ;; *) fail "SIGN_IDENTITY must be a Developer ID Application certificate" ;; esac
security find-identity -v -p codesigning | grep -Fq "\"$SIGN_IDENTITY\"" || fail "certificate not found in the keychain"
[ -z "$(git status --porcelain)" ] || fail "commit or stash changes first"
if [ "${DRAFT:-0}" = 1 ]; then
    command -v gh >/dev/null || fail "DRAFT=1 needs the gh command"
    [ -n "$(git branch -r --contains HEAD)" ] || fail "push this commit first"
    if gh release view "v$version" >/dev/null 2>&1; then fail "release v$version already exists"; fi
fi
notes="$(awk -v v="## $version" '$0 == v {on=1; next} on && /^## / {exit} on' ../CHANGELOG.md)"
[ -n "$(printf '%s' "$notes" | tr -d '[:space:]')" ] || fail "add a section for $version to CHANGELOG.md"

swift test
app="dist/Configurator for the Azeron Keyzen.app"
rm -rf dist
mkdir -p dist
OUT=dist VERSION="$version" BUILD_NUMBER="$(git rev-list --count HEAD)" UNIVERSAL=1 SIGN_IDENTITY="$SIGN_IDENTITY" ./build-app.sh

ditto -c -k --keepParent "$app" dist/upload.zip
xcrun notarytool submit dist/upload.zip --keychain-profile "$NOTARY_PROFILE" --wait
rm dist/upload.zip
xcrun stapler staple "$app"
xcrun stapler validate "$app"
spctl --assess --type execute --verbose "$app"

name="Configurator-for-the-Azeron-Keyzen-$version.zip"
zip="dist/$name"
ditto -c -k --keepParent "$app" "$zip"
(cd dist && shasum -a 256 "$name" | tee "$name.sha256")
if [ "${DRAFT:-0}" = 1 ]; then
    gh release create "v$version" "$zip" "$zip.sha256" --draft --target "$(git rev-parse HEAD)" \
        --title "Configurator for the Azeron Keyzen $version" --notes "$notes"
    echo "Draft release created. Review and publish it on GitHub."
fi
echo "Ready: $zip (nothing has been published)"
