// Run with Swift on a trusted copy of the verifier, independently of the download.
import CryptoKit
import Foundation

guard CommandLine.arguments.count == 2 else {
  print("Usage: swift Tools/verify-package.swift Awake-X.Y.Z-arm64.pkg")
  exit(2)
}
let file = CommandLine.arguments[1]
let key = try Curve25519.Signing.PublicKey(rawRepresentation:
  Data(base64Encoded: "1cxS+Zsb9gUoz/59HXQsFbSYM9Nq+6V9c0D6fJziRH8=")!)
let payload = try Data(contentsOf: URL(fileURLWithPath: file))
let signature = try String(contentsOfFile: file + ".sig", encoding: .utf8)
  .trimmingCharacters(in: .whitespacesAndNewlines)
guard let bytes = Data(base64Encoded: signature), key.isValidSignature(bytes, for: payload) else {
  print("Invalid Awake signature. Do not install.")
  exit(1)
}
print("Verified Awake package signature.")
