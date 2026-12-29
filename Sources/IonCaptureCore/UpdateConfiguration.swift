import Foundation

/// Whether this build carries what the updater needs. Unbundled runs and
/// builds without a signing key have no updater instead of a broken one.
public enum UpdateConfiguration {

    public static let feedURLKey = "SUFeedURL"
    public static let publicKeyKey = "SUPublicEDKey"

    /// Raw Ed25519 public keys are always 32 bytes.
    private static let publicKeyLength = 32

    public static func isComplete(in infoDictionary: [String: Any]) -> Bool {
        guard let feed = infoDictionary[feedURLKey] as? String, !feed.isEmpty,
              let encodedKey = infoDictionary[publicKeyKey] as? String,
              let key = Data(base64Encoded: encodedKey)
        else { return false }
        return key.count == publicKeyLength
    }
}
