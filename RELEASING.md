# Releasing

Releases are built on a Mac that has the Developer ID Application certificate for Robotic Snail Software LLC and a
`notarytool` keychain profile. Neither is stored in this repository.

1. Add a section for the new version to `CHANGELOG.md`. Its text becomes the release notes.
2. Test by hand: read profiles, edit and save a binding, use a software profile, stop it, and quit while holding a key.
3. Commit and push.
4. From `KeyzenKit`:

   ```sh
   SIGN_IDENTITY="Developer ID Application: Robotic Snail Software LLC (JANZDS5D43)" \
   NOTARY_PROFILE=keyzen-notary DRAFT=1 ./release.sh 0.1.0
   ```

   The script tests, builds a universal app, signs and notarizes it, checks Gatekeeper, and makes a draft GitHub release
   with the ZIP and its SHA-256 checksum.
5. Review the draft on GitHub, then publish it. Publishing creates the version tag.
