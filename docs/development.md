# Building and releasing Awake

## Build and verify

Use Xcode 27 or newer with Swift 6 and macOS developer tools. Local builds need an Apple Development signing identity in Keychain for hardened runtime library validation. The build downloads Sparkle 2.11.2 and checks its SHA-256 digest. Run from the repository root.

```sh
./test.sh
./build.sh
pkgutil --payload-files build/Awake.pkg
```

The build selects the valid Apple Development certificate with the latest expiry for a single team. Run `Tools/signing-identity.sh` to see the selection. When multiple teams are present, set `SIGN_IDENTITY` to a specific SHA-1 fingerprint from `security find-identity -v -p codesigning`. Renew without revoking the previous identity. The team signs all parts with the same certificate. A certificate change requires a new paired installer.

Edit [Awake.icon](../Packaging/Awake.icon) in Icon Composer. The build compiles the SVG and glass effects alongside the menu symbols and generates a fallback icon for older macOS versions.

Builds target the host architecture. The installer pairs each app with a helper that accepts that exact signed build. Rebuild and install them together. The app uses a normal IOKit idle assertion. [Apple documents that lid close can still cause sleep](https://developer.apple.com/documentation/iokit/kiopmassertiontypepreventuseridlesystemsleep).

## Measuring memory

Launch the installed app from Finder. Running its executable directly skips the [Launch Services environment](https://developer.apple.com/documentation/bundleresources/information-property-list/lsenvironment). The app and helper each request [space-efficient allocation](https://github.com/apple-oss-distributions/libmalloc/blob/main/src/malloc.c) through their own plists. This trades some allocation speed for lower memory use on systems that honor it. No session logic depends on it.

Measure Awake and `com.yashwanth.awake.guard` together. Record idle and active samples before the first menu open. Then open Settings, close the menu, wait for graphics buffers to settle and measure again. Report the peak separately.

## Preparing a release

Increment the version and build number in Packaging/Info.plist. Run the tests and build on Apple silicon. The default build uses an Apple Development identity for the executables and produces an unsigned installer. It does not require Developer ID or notarization. If distributing a notarized package in the future, sign and staple it before preparing updates.

Create a GitHub **draft** tagged `vX.Y.Z` for the exact version in the package. Write the notes once in the draft body. Lead with what changed, use simple Markdown and absolute links, and review the entire body. Users see it in Sparkle before they choose **Install Update**.

Run `Tools/prepare-update.sh build` on the release Mac after the package is final. The script reads that draft with the authenticated GitHub CLI (`gh`) and embeds its Markdown in the signed feed. Missing, empty or mismatched notes stop preparation. For offline preparation use `Tools/prepare-update.sh build --notes-file release.md` and use that same UTF-8 file for the GitHub body. If the notes change, rerun preparation and replace the draft’s appcast before publishing. Published feeds are snapshots.

The script verifies the embedded version, installer scripts, launch daemon configuration, component certificates and exact helper pairing, signs the update and feed using the publisher’s Sparkle key in Keychain, and writes a SHA-256 checksum. It does not upload anything. Keep the private key on the release Mac. Sparkle signatures protect in-app updates. They do not grant Apple approval to the first download.

Check the public identity before sharing. Apple Development signatures can expose the account email inside every signed executable. Inspect `codesign -dvvv /path/to/Awake.app` privately. If that identity is unsuitable for publication, use a different signing identity and rebuild the complete package. Never edit a signed certificate.

Keep each named package in the same output directory for the duplicate version check. Check existing GitHub tags and drafts too. A rebuild for distribution needs a fresh version and build number. Test the exact bytes from the draft before publishing. GitHub locks immutable release assets and tags on publication.

Attach `Awake-X.Y.Z-arm64.pkg`, `Awake-X.Y.Z-arm64.pkg.sig`, `Awake-X.Y.Z-arm64.pkg.sha256` and `appcast.xml` unchanged to the GitHub release tagged `vX.Y.Z`. Test a browser download before marking the release stable and latest. The in-app checker ignores prereleases.

Build from the exact tagged commit. Link the corresponding source archive, including the build and installer scripts, and the matching [Sparkle source](https://github.com/sparkle-project/Sparkle/tags) alongside the installer. Keep those sources available for as long as the installer is offered.
