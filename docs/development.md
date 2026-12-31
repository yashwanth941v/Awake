# Building and releasing Awake

## Build and verify

Use Xcode 27 or newer with Swift 6 and macOS developer tools. Local builds need an Apple Development signing identity in Keychain for hardened runtime library validation. The build downloads Sparkle 2.11.2 and checks its SHA-256 digest. Run from the repository root.

```sh
./test.sh
./build.sh
pkgutil --payload-files build/Awake.pkg
```

Edit [Awake.icon](../Packaging/Awake.icon) in Icon Composer. The build compiles the SVG and glass effects alongside the menu symbols and generates a fallback icon for older macOS versions.

Builds target the host architecture. The installer pairs each app with a helper that accepts that exact signed build. Rebuild and install them together. The app uses a normal IOKit idle assertion. [Apple documents that lid close can still cause sleep](https://developer.apple.com/documentation/iokit/kiopmassertiontypepreventuseridlesystemsleep).

## Preparing a release

Increment the version and build number in Packaging/Info.plist. Run the tests and build on Apple silicon. The default build uses an Apple Development identity for the executables and produces an unsigned installer. It does not require Developer ID or notarization. If distributing a notarized package in the future, sign and staple it before preparing updates.

Run `Tools/prepare-update.sh build` on the release Mac after the package is final. It verifies the embedded version and installer guard, signs the update and feed using the publisher’s Sparkle key in Keychain, and writes a SHA-256 checksum. It does not upload anything. Keep the private key on the release Mac. Sparkle signatures protect in-app updates. They do not grant Apple approval to the first download.

Attach `Awake-X.Y.Z-arm64.pkg`, `Awake-X.Y.Z-arm64.pkg.sha256` and `appcast.xml` unchanged to the GitHub release tagged `vX.Y.Z`. Test a browser download before marking the release stable and latest. The in-app checker ignores prereleases.

Build from the exact tagged commit. Link the corresponding source archive, including the build and installer scripts, and the matching [Sparkle source](https://github.com/sparkle-project/Sparkle/tags) alongside the installer. Keep those sources available for as long as the installer is offered.
