import Foundation

public struct ReceiveRecord: Codable, Equatable, Sendable {
    public let index: Int
    public let label: String
    public init(index: Int, label: String) { self.index = index; self.label = label }
}
public struct WalletAccount: Codable, Equatable, Identifiable, Sendable {
    public let index: Int
    public var name: String
    public var nextAddressIndex: Int
    public var recent: [ReceiveRecord]
    public var workflow: ProjectWorkflow?
    public var id: Int { index }
    public init(index: Int, name: String, nextAddressIndex: Int = 0, recent: [ReceiveRecord] = [], workflow: ProjectWorkflow? = nil) throws {
        self.index = index; self.name = name; self.nextAddressIndex = nextAddressIndex; self.recent = recent; self.workflow = workflow
        try validate()
    }
    public func validate() throws {
        try workflow?.validate(account: self)
        guard (0...0x7fffffff).contains(index), (0...0x7fffffff).contains(nextAddressIndex),
              !name.isEmpty, name == cleanLabel(name), name.count <= 60, recent.count <= 100000,
              recent.allSatisfy({ (0..<nextAddressIndex).contains($0.index) && $0.label == cleanLabel($0.label) }),
              zip(recent, recent.dropFirst()).allSatisfy({ $0.index < $1.index }) else {
            throw DerivationError.invalid("Invalid account metadata.")
        }
    }
    public func issuing(engine: WalletDerivation, testnet: Bool, label: String) throws -> (WalletAccount, String) {
        guard nextAddressIndex < 0x7fffffff, recent.count < 100000 else { throw DerivationError.invalid("Address index exhausted.") }
        let address = try engine.derive(path: "\(Self.path(index, testnet))/0/\(nextAddressIndex)", testnet: testnet).native
        var updated = self
        updated.recent.append(ReceiveRecord(index: nextAddressIndex, label: cleanLabel(label)))
        updated.nextAddressIndex += 1
        return (updated, address)
    }
    public static func path(_ index: Int, _ testnet: Bool) -> String { "m/84'/\(testnet ? 1 : 0)'/\(index)'" }
    public func recoveryCard(engine: WalletDerivation, testnet: Bool, usesPassphrase: Bool) throws -> String {
        let path = Self.path(index, testnet)
        return """
        WalletManager recovery card v1
        Account: \(name)
        Network: \(testnet ? "Testnet" : "Mainnet")
        Type: Native SegWit (BIP84 / P2WPKH)
        Root fingerprint: \(try engine.fingerprint)
        Account path: \(path)
        Reference address path: \(path)/0/0
        Reference address: \(try engine.derive(path: "\(path)/0/0", testnet: testnet).native)
        Next receive index: \(nextAddressIndex)
        BIP39 passphrase required: \(usesPassphrase ? "yes, use the original" : "no")
        Metadata only. Keep the recovery words and any passphrase separately. Do not share publicly.
        """
    }
}
public func cleanLabel(_ value: String) -> String {
    String(String.UnicodeScalarView(value.trimmingCharacters(in: .whitespacesAndNewlines).unicodeScalars.filter { !CharacterSet.controlCharacters.contains($0) }.prefix(60)))
}
public func matchesReferenceAddress(_ expected: String, _ candidate: String) -> Bool {
    let candidate = candidate.trimmingCharacters(in: .whitespacesAndNewlines)
    return candidate == expected || candidate == expected.uppercased()
}
public struct AccountMetadata: Codable, Sendable {
    public let format: String
    public let version: Int
    public let walletId: String
    public let network: String
    public let accounts: [WalletAccount]
    public init(walletId: String, testnet: Bool, accounts: [WalletAccount]) {
        format = "walletmanager-accounts"; version = accounts.contains { $0.workflow != nil } ? 2 : 1; self.walletId = walletId
        network = testnet ? "testnet" : "mainnet"; self.accounts = accounts
    }
    public func encoded() throws -> Data { try JSONEncoder().encode(self) }
    public static func decode(_ data: Data, walletId: String, testnet: Bool) throws -> [WalletAccount] {
        guard data.count <= 8_000_000,
              let object = try JSONSerialization.jsonObject(with: data) as? [String: Any],
              Set(object.keys) == Set(["format", "version", "walletId", "network", "accounts"]),
              let rows = object["accounts"] as? [[String: Any]] else { throw DerivationError.invalid("Invalid metadata format.") }
        for row in rows {
            guard Set(row.keys) == Set(["index", "name", "nextAddressIndex", "recent"] + (row["workflow"] == nil ? [] : ["workflow"])),
                  let records = row["recent"] as? [[String: Any]],
                  records.allSatisfy({ Set($0.keys) == Set(["index", "label"]) }) else { throw DerivationError.invalid("Unexpected metadata fields.") }
        }
        for row in rows {
            if let workflow = row["workflow"] as? [String: Any] {
                guard Set(workflow.keys) == Set(["project", "invoices"]), let invoices = workflow["invoices"] as? [[String: Any]],
                      invoices.allSatisfy({ Set($0.keys) == Set(["index", "label", "amountSats", "createdAt", "state"]) }) else { throw DerivationError.invalid("Unexpected workflow fields.") }
            }
        }
        let doc = try JSONDecoder().decode(Self.self, from: data)
        guard doc.format == "walletmanager-accounts", (1...2).contains(doc.version), (doc.version == 2) == doc.accounts.contains(where: { $0.workflow != nil }), doc.walletId == walletId,
              doc.network == (testnet ? "testnet" : "mainnet"), doc.accounts.count <= 1000,
              Set(doc.accounts.map(\.index)).count == doc.accounts.count else {
            throw DerivationError.invalid("Metadata belongs to another wallet, passphrase or network, or has an unsupported format.")
        }
        try doc.accounts.forEach { try $0.validate() }
        return doc.accounts
    }
    public static func merge(_ current: [WalletAccount], _ incoming: [WalletAccount]) throws -> [WalletAccount] {
        guard current.count <= 1000, incoming.count <= 1000,
              Set(current.map(\.index)).count == current.count,
              Set(incoming.map(\.index)).count == incoming.count else { throw DerivationError.invalid("Duplicate or excessive accounts.") }
        try current.forEach { try $0.validate() }
        var result = Dictionary(uniqueKeysWithValues: current.map { ($0.index, $0) })
        for item in incoming {
            try item.validate()
            if var old = result[item.index] {
                var records = Dictionary(uniqueKeysWithValues: old.recent.map { ($0.index, $0) })
                for record in item.recent {
                    guard records[record.index] == nil || records[record.index] == record else { throw DerivationError.invalid("Conflicting address label.") }
                    records[record.index] = record
                }
                old.workflow = try old.workflow?.merging(item.workflow) ?? item.workflow
                old.nextAddressIndex = max(old.nextAddressIndex, item.nextAddressIndex)
                old.recent = records.values.sorted { $0.index < $1.index }
                try old.validate(); result[item.index] = old
            } else { result[item.index] = item }
        }
        guard result.count <= 1000 else { throw DerivationError.invalid("Too many accounts.") }
        return result.values.sorted { $0.index < $1.index }
    }
}

/// One process lock serializes independent screen instances. Atomic replacement precedes address disclosure.
public final class AccountFileStore {
    private static let lock = NSRecursiveLock()
    private let file: URL, walletId: String, testnet: Bool
    public init(directory: URL, walletId: String, testnet: Bool) {
        self.walletId = walletId; self.testnet = testnet
        file = directory.appendingPathComponent("\(testnet ? "testnet" : "mainnet")-\(walletId).json")
    }
    public func load() throws -> [WalletAccount] {
        Self.lock.lock(); defer { Self.lock.unlock() }
        guard FileManager.default.fileExists(atPath: file.path) else { return [] }
        return try AccountMetadata.decode(Data(contentsOf: file), walletId: walletId, testnet: testnet)
    }
    public func save(expected: [WalletAccount], accounts: [WalletAccount]) throws {
        Self.lock.lock(); defer { Self.lock.unlock() }
        guard try load() == expected else { throw DerivationError.invalid("Metadata changed. Reopen this screen.") }
        guard expected.allSatisfy({ old in accounts.contains { $0.index == old.index && $0.nextAddressIndex >= old.nextAddressIndex && old.recent.allSatisfy($0.recent.contains) && (old.workflow == nil || $0.workflow?.preserves(old.workflow) == true) } }) else { throw DerivationError.invalid("Receive indices cannot decrease.") }
        let data = try AccountMetadata(walletId: walletId, testnet: testnet, accounts: accounts).encoded()
        _ = try AccountMetadata.decode(data, walletId: walletId, testnet: testnet)
        try FileManager.default.createDirectory(at: file.deletingLastPathComponent(), withIntermediateDirectories: true)
        try data.write(to: file, options: .atomic)
        #if os(iOS)
        try FileManager.default.setAttributes([.protectionKey: FileProtectionType.completeUntilFirstUserAuthentication], ofItemAtPath: file.path)
        #endif
        guard try Data(contentsOf: file) == data else { throw DerivationError.invalid("Could not verify metadata write.") }
    }
    public func importing(_ data: Data) throws -> [WalletAccount] {
        Self.lock.lock(); defer { Self.lock.unlock() }
        let current = try load()
        let merged = try AccountMetadata.merge(current, AccountMetadata.decode(data, walletId: walletId, testnet: testnet))
        try save(expected: current, accounts: merged)
        return merged
    }
}
