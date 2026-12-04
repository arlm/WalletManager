import Foundation

public struct WatchAccountMetadata: Codable, Equatable, Sendable {
    public var format = "walletmanager-watch"
    public var version = 2
    public var lookahead: Int = 20
    public var network: String
    public var receive: String, change: String
    public var through: [Int]
    public var budget: String?
    public var endpoint: String
    public var archived: Bool
    public var archiveReason: String
    public init(testnet: Bool, receive: String, change: String, through: [Int], budget: String?, endpoint: String, archived: Bool = false, archiveReason: String = "", lookahead: Int = 20) {
        self.lookahead = lookahead
        network = testnet ? "testnet" : "mainnet"; self.receive = receive; self.change = change; self.through = through
        self.budget = budget; self.endpoint = endpoint; self.archived = archived; self.archiveReason = archiveReason
    }
    public func validate(testnet: Bool) throws {
        guard format == "walletmanager-watch", version == 2, (1...100).contains(lookahead), network == (testnet ? "testnet" : "mainnet"),
              through.count == 2, through.allSatisfy({ (0...1979).contains($0) }), archiveReason.count <= 200,
              !archived || !archiveReason.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else { throw DerivationError.invalid("Invalid watch metadata.") }
        _ = try WatchDescriptor.pair(receive, change, testnet: testnet)
        if let budget { _ = try parseSatoshis(budget) }
        if !endpoint.isEmpty { _ = try ChainReader.endpoint(endpoint) }
    }
    public func encoded() throws -> Data {
        let data = try JSONEncoder().encode(self)
        // Codable omits optional nils; normalize the public schema to explicit null.
        var object = try JSONSerialization.jsonObject(with: data) as! [String: Any]
        if budget == nil { object["budget"] = NSNull() }
        return try JSONSerialization.data(withJSONObject: object, options: [.sortedKeys, .withoutEscapingSlashes])
    }
    public static func decode(_ data: Data, testnet: Bool) throws -> Self {
        guard data.count <= 10000, var object = try JSONSerialization.jsonObject(with: data) as? [String: Any] else { throw DerivationError.invalid("Invalid watch metadata fields.") }
        guard let number = object["version"] as? NSNumber, CFGetTypeID(number) != CFBooleanGetTypeID(), number.doubleValue == Double(number.intValue) else { throw DerivationError.invalid("Invalid watch metadata version.") }
        let version = number.intValue
        let fields = Set(["format","version","network","receive","change","through","budget","endpoint","archived","archiveReason"])
        guard (version == 1 && Set(object.keys) == fields) || (version == 2 && Set(object.keys) == fields.union(["lookahead"])) else { throw DerivationError.invalid("Invalid watch metadata fields.") }
        if version == 1 { object["version"] = 2; object["lookahead"] = 20 }
        let doc = try JSONDecoder().decode(Self.self, from: JSONSerialization.data(withJSONObject: object)); try doc.validate(testnet: testnet); return doc
    }
}
/// Atomic, verified writes; snapshots are deliberately excluded.
public final class WatchAccountFileStore {
    private static let lock = NSRecursiveLock()
    private let file: URL
    private let testnet: Bool
    public init(directory: URL, testnet: Bool) { self.testnet = testnet; file = directory.appendingPathComponent("watch-\(testnet ? "testnet" : "mainnet").json") }
    public func load() throws -> Data? {
        Self.lock.lock(); defer { Self.lock.unlock() }
        guard FileManager.default.fileExists(atPath: file.path) else { return nil }
        let data = try Data(contentsOf: file); _ = try WatchAccountMetadata.decode(data, testnet: testnet); return data
    }
    public func save(expected: Data?, metadata: WatchAccountMetadata) throws -> Data {
        Self.lock.lock(); defer { Self.lock.unlock() }
        guard try load() == expected else { throw DerivationError.invalid("Watch account changed. Reopen this screen.") }
        if let expected, let old = try? WatchAccountMetadata.decode(expected, testnet: testnet), old.receive == metadata.receive, old.change == metadata.change {
            guard zip(old.through, metadata.through).allSatisfy({ $1 >= $0 }) else { throw DerivationError.invalid("Known discovery indices cannot decrease.") }
        }
        try metadata.validate(testnet: testnet); let data = try metadata.encoded()
        try FileManager.default.createDirectory(at: file.deletingLastPathComponent(), withIntermediateDirectories: true)
        try data.write(to: file, options: .atomic)
        guard try Data(contentsOf: file) == data else { throw DerivationError.invalid("Could not verify metadata write.") }
        return data
    }
}
