import Foundation
import Security
import CryptoKit

/// The client certificate the app presents to the TV.
/// The TV remembers this certificate after pairing, so it must stay the same between launches.
struct ClientIdentity {
    let identity: SecIdentity
    let certificate: SecCertificate

    static let shared: ClientIdentity? = load()

    private static func load() -> ClientIdentity? {
        guard let url = Bundle.main.url(forResource: "client", withExtension: "p12"),
              let data = try? Data(contentsOf: url) else { return nil }
        let options: [String: Any] = [kSecImportExportPassphrase as String: "atvremote"]
        var items: CFArray?
        guard SecPKCS12Import(data as CFData, options as CFDictionary, &items) == errSecSuccess,
              let array = items as? [[String: Any]],
              let entry = array.first,
              let rawIdentity = entry[kSecImportItemIdentity as String] else { return nil }
        let identity = rawIdentity as! SecIdentity
        var certificate: SecCertificate?
        guard SecIdentityCopyCertificate(identity, &certificate) == errSecSuccess,
              let certificate else { return nil }
        return ClientIdentity(identity: identity, certificate: certificate)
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
