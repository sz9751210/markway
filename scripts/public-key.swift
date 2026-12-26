// Prints the public key for the private signing key read from standard input.
import CryptoKit
import Foundation
let input = String(decoding: FileHandle.standardInput.readDataToEndOfFile(), as: UTF8.self)
guard let seed = Data(base64Encoded: input.trimmingCharacters(in: .whitespacesAndNewlines)),
      let key = try? Curve25519.Signing.PrivateKey(rawRepresentation: seed) else {
    FileHandle.standardError.write(Data("Not a valid signing key\n".utf8))
    exit(1)
}
print(key.publicKey.rawRepresentation.base64EncodedString())
