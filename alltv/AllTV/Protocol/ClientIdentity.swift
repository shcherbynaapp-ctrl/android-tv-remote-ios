import Foundation
import Security
import CryptoKit

/// The client certificate the app presents to the TV.
/// It is generated on the device on first launch and kept in the Keychain,
/// because the TV remembers this certificate after pairing.
struct ClientIdentity {
    let identity: SecIdentity
    let certificate: SecCertificate

    static let shared: ClientIdentity? = loadOrCreate()

    private static let label = "tvremote.client.identity"
    private static let keyTag = Data("tvremote.client.key".utf8)

    private static func loadOrCreate() -> ClientIdentity? {
        if let existing = load() { return existing }
        // Clean any half-created leftovers, then generate a new key and certificate.
        SecItemDelete([kSecClass as String: kSecClassKey, kSecAttrApplicationTag as String: keyTag] as CFDictionary)
        SecItemDelete([kSecClass as String: kSecClassCertificate, kSecAttrLabel as String: label] as CFDictionary)
        guard create() else { return nil }
        return load()
    }

    private static func load() -> ClientIdentity? {
        let query: [String: Any] = [
            kSecClass as String: kSecClassIdentity,
            kSecAttrLabel as String: label,
            kSecReturnRef as String: true,
            kSecMatchLimit as String: kSecMatchLimitOne
        ]
        var result: CFTypeRef?
        let identity: SecIdentity
        if SecItemCopyMatching(query as CFDictionary, &result) == errSecSuccess, let result {
            identity = result as! SecIdentity
        } else if let found = findBySubject() {
            identity = found
        } else {
            return nil
        }
        var certificate: SecCertificate?
        guard SecIdentityCopyCertificate(identity, &certificate) == errSecSuccess, let certificate else { return nil }
        return ClientIdentity(identity: identity, certificate: certificate)
    }

    /// Fallback lookup: any identity whose certificate is our CN=atvremote certificate.
    private static func findBySubject() -> SecIdentity? {
        let query: [String: Any] = [
            kSecClass as String: kSecClassIdentity,
            kSecReturnRef as String: true,
            kSecMatchLimit as String: kSecMatchLimitAll
        ]
        var result: CFTypeRef?
        guard SecItemCopyMatching(query as CFDictionary, &result) == errSecSuccess,
              let items = result as? [SecIdentity] else { return nil }
        return items.first { identity in
            var cert: SecCertificate?
            SecIdentityCopyCertificate(identity, &cert)
            return cert.flatMap { SecCertificateCopySubjectSummary($0) as String? } == "atvremote"
        }
    }

    private static func create() -> Bool {
        let keyAttributes: [String: Any] = [
            kSecAttrKeyType as String: kSecAttrKeyTypeRSA,
            kSecAttrKeySizeInBits as String: 2048,
            kSecPrivateKeyAttrs as String: [
                kSecAttrIsPermanent as String: true,
                kSecAttrApplicationTag as String: keyTag,
                kSecAttrLabel as String: label,
                kSecAttrAccessible as String: kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly
            ] as [String: Any]
        ]
        var error: Unmanaged<CFError>?
        guard let privateKey = SecKeyCreateRandomKey(keyAttributes as CFDictionary, &error),
              let publicKey = SecKeyCopyPublicKey(privateKey),
              let publicDER = SecKeyCopyExternalRepresentation(publicKey, nil) as Data?,
              let certDER = SelfSignedCertificate.make(publicKeyPKCS1: [UInt8](publicDER), privateKey: privateKey),
              let certificate = SecCertificateCreateWithData(nil, Data(certDER) as CFData) else { return false }

        let add: [String: Any] = [
            kSecClass as String: kSecClassCertificate,
            kSecValueRef as String: certificate,
            kSecAttrLabel as String: label,
            kSecAttrAccessible as String: kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly
        ]
        let status = SecItemAdd(add as CFDictionary, nil)
        return status == errSecSuccess || status == errSecDuplicateItem
    }
}

/// Builds a minimal self-signed X.509 v3 certificate (RSA / SHA-256), CN=atvremote.
enum SelfSignedCertificate {
    private static let sha256WithRSA: [UInt8] = [0x06, 0x09, 0x2A, 0x86, 0x48, 0x86, 0xF7, 0x0D, 0x01, 0x01, 0x0B]
    private static let rsaEncryption: [UInt8] = [0x06, 0x09, 0x2A, 0x86, 0x48, 0x86, 0xF7, 0x0D, 0x01, 0x01, 0x01]
    private static let commonName: [UInt8] = [0x06, 0x03, 0x55, 0x04, 0x03]
    private static let null: [UInt8] = [0x05, 0x00]

    static func make(publicKeyPKCS1: [UInt8], privateKey: SecKey) -> [UInt8]? {
        let algorithm = der(0x30, sha256WithRSA + null)
        let name = der(0x30, der(0x31, der(0x30, commonName + der(0x0C, Array("atvremote".utf8)))))

        var serial = (0..<8).map { _ in UInt8.random(in: 0...255) }
        serial[0] = (serial[0] & 0x7F) | 0x01

        let now = Date()
        let notBefore = now.addingTimeInterval(-86_400)
        let notAfter = now.addingTimeInterval(20 * 365 * 86_400)
        let validity = der(0x30, utcTime(notBefore) + utcTime(notAfter))

        let spki = der(0x30, der(0x30, rsaEncryption + null) + der(0x03, [0x00] + publicKeyPKCS1))

        let tbs = der(0x30,
                      der(0xA0, der(0x02, [0x02])) +   // version v3
                      der(0x02, serial) +
                      algorithm +
                      name +                            // issuer
                      validity +
                      name +                            // subject
                      spki)

        var error: Unmanaged<CFError>?
        guard let signature = SecKeyCreateSignature(privateKey, .rsaSignatureMessagePKCS1v15SHA256,
                                                    Data(tbs) as CFData, &error) as Data? else { return nil }
        return der(0x30, tbs + algorithm + der(0x03, [0x00] + [UInt8](signature)))
    }

    private static func der(_ tag: UInt8, _ content: [UInt8]) -> [UInt8] {
        var out: [UInt8] = [tag]
        let n = content.count
        if n < 0x80 {
            out.append(UInt8(n))
        } else {
            var lengthBytes: [UInt8] = []
            var v = n
            while v > 0 {
                lengthBytes.insert(UInt8(v & 0xFF), at: 0)
                v >>= 8
            }
            out.append(0x80 | UInt8(lengthBytes.count))
            out.append(contentsOf: lengthBytes)
        }
        out.append(contentsOf: content)
        return out
    }

    private static func utcTime(_ date: Date) -> [UInt8] {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.timeZone = TimeZone(identifier: "UTC")
        formatter.dateFormat = "yyMMddHHmmss'Z'"
        return der(0x17, Array(formatter.string(from: date).utf8))
    }
}

enum PairingCrypto {
    /// RSA modulus and exponent of a certificate's public key, without leading zero bytes.
    static func rsaComponents(of certificate: SecCertificate) -> (modulus: [UInt8], exponent: [UInt8])? {
        guard let key = SecCertificateCopyKey(certificate),
              let external = SecKeyCopyExternalRepresentation(key, nil) as Data? else { return nil }
        // PKCS#1 RSAPublicKey ::= SEQUENCE { modulus INTEGER, publicExponent INTEGER }
        var reader = DERReader(bytes: [UInt8](external))
        guard reader.readTag() == 0x30, reader.readLength() != nil,
              reader.readTag() == 0x02, let nLen = reader.readLength(), let n = reader.read(nLen),
              reader.readTag() == 0x02, let eLen = reader.readLength(), let e = reader.read(eLen)
        else { return nil }
        return (stripZeros(n), stripZeros(e))
    }

    /// Computes the pairing secret from the 6-character hex code shown on the TV.
    /// Returns nil if the code is malformed or does not match (first byte is a checksum).
    static func secret(code: String, client: SecCertificate, server: SecCertificate) -> Data? {
        let clean = code.uppercased().filter { $0.isHexDigit }
        guard clean.count == 6,
              let codeBytes = hexBytes(clean),
              let c = rsaComponents(of: client),
              let s = rsaComponents(of: server) else { return nil }
        var hasher = SHA256()
        hasher.update(data: c.modulus)
        hasher.update(data: c.exponent)
        hasher.update(data: s.modulus)
        hasher.update(data: s.exponent)
        hasher.update(data: Array(codeBytes[1...2]))
        let digest = Array(hasher.finalize())
        guard digest[0] == codeBytes[0] else { return nil }
        return Data(digest)
    }

    private static func stripZeros(_ bytes: [UInt8]) -> [UInt8] {
        let trimmed = bytes.drop { $0 == 0 }
        return trimmed.isEmpty ? [0] : Array(trimmed)
    }

    private static func hexBytes(_ hex: String) -> [UInt8]? {
        var out = [UInt8]()
        var chars = Array(hex)
        while chars.count >= 2 {
            guard let b = UInt8(String(chars[0...1]), radix: 16) else { return nil }
            out.append(b)
            chars.removeFirst(2)
        }
        return out
    }
}

private struct DERReader {
    let bytes: [UInt8]
    var index = 0

    init(bytes: [UInt8]) { self.bytes = bytes }

    mutating func readTag() -> UInt8? {
        guard index < bytes.count else { return nil }
        defer { index += 1 }
        return bytes[index]
    }

    mutating func readLength() -> Int? {
        guard index < bytes.count else { return nil }
        let first = bytes[index]
        index += 1
        if first & 0x80 == 0 { return Int(first) }
        let count = Int(first & 0x7F)
        guard count > 0, count <= 4, index + count <= bytes.count else { return nil }
        var length = 0
        for _ in 0..<count {
            length = (length << 8) | Int(bytes[index])
            index += 1
        }
        return length
    }

    mutating func read(_ count: Int) -> [UInt8]? {
        guard index + count <= bytes.count else { return nil }
        defer { index += count }
        return Array(bytes[index..<(index + count)])
    }
}
