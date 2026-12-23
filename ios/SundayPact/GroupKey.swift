import CryptoKit
import Foundation

/// The secret behind a group. It is in the invite link and on members' phones, and never goes to iCloud's database, so what
/// the app stores there can't be read by anyone else, the app's owner included.
struct GroupKey: Codable, Equatable {
    let text: String

    /// 32 random bytes, written the way links like them.
    init?(_ text: String) {
        guard let bytes = GroupKey.bytes(text), bytes.count == 32 else { return nil }
        self.text = text
    }

    /// The key at the end of an invite link: the web page's address, or the app's own.
    init?(link: String) {
        guard let url = URLComponents(string: link), let key = url.fragment else { return nil }
        let ours = url.scheme == "sundaypact" && url.host == "join"
        let page = url.scheme == "https" && url.host == GroupKey.page.host() && url.path == GroupKey.page.path()
        guard ours || page else { return nil }
        self.init(key)
    }

    static let page = URL(string: "https://bereketbarkley27.github.io/sunday-pact/join.html")!

    /// Browsers keep what follows the # to themselves, so the key never reaches the web server.
    var link: String { GroupKey.page.absoluteString + "#" + text }

    /// Where the group is stored. It says nothing about the key.
    var place: String { derive("place").withUnsafeBytes { $0.map { String(format: "%02x", $0) }.joined() } }

    /// Scrambles a record. Its name is sealed in too, so one record can't be passed off as another.
    func seal(_ value: some Encodable, as name: String) throws -> Data {
        guard let sealed = try AES.GCM.seal(JSONEncoder().encode(value), using: derive("words"), authenticating: Data(name.utf8)).combined else {
            throw CocoaError(.coderInvalidValue)
        }
        return sealed
    }

    func open<T: Decodable>(_ data: Data, as name: String) -> T? {
        guard let box = try? AES.GCM.SealedBox(combined: data),
              let plain = try? AES.GCM.open(box, using: derive("words"), authenticating: Data(name.utf8)) else { return nil }
        return try? JSONDecoder().decode(T.self, from: plain)
    }

    private func derive(_ use: String) -> SymmetricKey {
        HKDF<SHA256>.deriveKey(inputKeyMaterial: SymmetricKey(data: GroupKey.bytes(text) ?? Data()), info: Data("sunday-pact \(use)".utf8), outputByteCount: 32)
    }

    private static func bytes(_ text: String) -> Data? {
        let plain = text.replacingOccurrences(of: "-", with: "+").replacingOccurrences(of: "_", with: "/")
        return Data(base64Encoded: plain + String(repeating: "=", count: (4 - plain.count % 4) % 4))
    }
}
