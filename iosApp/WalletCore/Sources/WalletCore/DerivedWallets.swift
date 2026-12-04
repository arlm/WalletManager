import Foundation

public struct DerivedWalletRecord: Codable, Equatable, Sendable {
    public let index: Int, name: String, testnet: Bool, rootPassphraseRequired: Bool, childPassphraseRequired: Bool
    public let profile: String, childFingerprint: String, references: [String]
    public var path: String { "m/83696968'/39'/0'/12'/\(index)'" }
}
public struct DerivedRegistry: Codable, Equatable, Sendable {
    public var format = "walletmanager-bip85", version = 1
    public let walletId: String
    public var nextIndex = 0
    public var records: [DerivedWalletRecord] = []
    public init(walletId: String) { self.walletId = walletId }
    public func encoded() throws -> Data { let data = try JSONEncoder().encode(self); _ = try Self.decode(data, walletId: walletId); return data }
    public static func decode(_ data: Data, walletId: String) throws -> Self {
        guard data.count <= 1_000_000, let doc = try JSONSerialization.jsonObject(with: data) as? [String:Any], Set(doc.keys) == Set(["format","version","walletId","nextIndex","records"]),
              let rows = doc["records"] as? [[String:Any]], rows.allSatisfy({ Set($0.keys) == Set(["index","name","testnet","rootPassphraseRequired","childPassphraseRequired","profile","childFingerprint","references"]) }) else { throw DerivationError.invalid("Unexpected derived wallet metadata.") }
        let d = try JSONDecoder().decode(Self.self, from: data)
        guard d.format == "walletmanager-bip85", d.version == 1, d.walletId == walletId, walletId.range(of: "^[0-9a-f]{64}$", options: .regularExpression) != nil,
              (0...0x80000000).contains(d.nextIndex), d.records.count <= 1000, Set(d.records.map(\.index)).count == d.records.count else { throw DerivationError.invalid("Wrong parent, passphrase or metadata format.") }
        for r in d.records {
            guard r.index >= 0, r.index < d.nextIndex, !r.name.isEmpty, r.name == cleanDerivedName(r.name), r.profile == (r.testnet || r.childPassphraseRequired ? "generic-bip39-bip84-en12-v1" : "bluewallet-bip84-en12-v1"), r.childFingerprint.range(of: "^[0-9a-f]{8}$",options:.regularExpression) != nil,
                  r.references.count == 3, r.references.allSatisfy({ $0.range(of: "^\(r.testnet ? "tb" : "bc")1q[023456789acdefghjklmnpqrstuvwxyz]{38}$", options:.regularExpression) != nil }) else { throw DerivationError.invalid("Invalid reservation.") }
        }
        return d
    }
    public func merging(_ other: Self) throws -> Self {
        guard walletId == other.walletId else { throw DerivationError.invalid("Wrong parent.") }
        var all = Dictionary(uniqueKeysWithValues: records.map { ($0.index,$0) })
        for r in other.records { if let old = all[r.index], old != r { throw DerivationError.invalid("Conflicting reservation.") }; all[r.index] = r }
        var result = self; result.nextIndex = max(nextIndex, other.nextIndex); result.records = all.values.sorted { $0.index < $1.index }
        _ = try result.encoded(); return result
    }
}
public func cleanDerivedName(_ value: String) -> String {
    String(String.UnicodeScalarView(value.trimmingCharacters(in:.whitespacesAndNewlines).unicodeScalars.filter { !CharacterSet.controlCharacters.contains($0) }.prefix(60)))
}
public struct RecreatedChild { public let mnemonic: String, fingerprint: String, references: [String] }
public func recreateChild(parent: WalletDerivation, index: Int, testnet: Bool, passphrase: String = "") throws -> RecreatedChild {
    let child = try parent.child(index:index)
    let mnemonic = try Mnemonic(words:child.mnemonic.split(separator:" ").map(String.init),language:.english)
    let engine = try WalletDerivation(seed:WalletDerivation.bip39Seed(mnemonic,passphrase:passphrase))
    return try RecreatedChild(mnemonic:child.mnemonic,fingerprint:engine.fingerprint,references:(0...2).map { try engine.derive(path:"m/84'/\(testnet ? 1 : 0)'/0'/0/\($0)",testnet:testnet).native })
}
public final class DerivedWalletStore {
    private static let lock = NSRecursiveLock()
    private let file: URL, parent: WalletDerivation
    public init(directory: URL, parent: WalletDerivation) throws { self.parent = parent; file = directory.appendingPathComponent("\(try parent.walletId).json") }
    public func load() throws -> DerivedRegistry {
        Self.lock.lock(); defer { Self.lock.unlock() }
        if !FileManager.default.fileExists(atPath:file.path) { return DerivedRegistry(walletId:try parent.walletId) }
        let attributes = try FileManager.default.attributesOfItem(atPath:file.path)
        guard (attributes[.size] as? NSNumber)?.intValue ?? Int.max <= 1_000_000 else { throw DerivationError.invalid("Metadata too large.") }
        return try DerivedRegistry.decode(Data(contentsOf:file),walletId:parent.walletId)
    }
    private func save(_ next: DerivedRegistry, expected: DerivedRegistry) throws -> DerivedRegistry {
        guard try load() == expected else { throw DerivationError.invalid("Metadata changed. Reopen this screen.") }
        let data = try next.encoded()
        try FileManager.default.createDirectory(at:file.deletingLastPathComponent(),withIntermediateDirectories:true)
        try data.write(to:file,options:.atomic)
        #if os(iOS)
        try FileManager.default.setAttributes([.protectionKey:FileProtectionType.completeUntilFirstUserAuthentication],ofItemAtPath:file.path)
        #endif
        guard try load() == next else { throw DerivationError.invalid("Could not verify metadata write.") }; return next
    }
    public func reserve(expected: DerivedRegistry, name: String, testnet: Bool, rootPassphraseRequired: Bool, childPassphrase: String) throws -> DerivedRegistry {
        Self.lock.lock(); defer { Self.lock.unlock() }
        guard expected.nextIndex <= 0x7fffffff, expected.records.count < 1000, !cleanDerivedName(name).isEmpty else { throw DerivationError.invalid("Choose a name or restore metadata.") }
        let child = try recreateChild(parent:parent,index:expected.nextIndex,testnet:testnet,passphrase:childPassphrase)
        let r = DerivedWalletRecord(index:expected.nextIndex,name:cleanDerivedName(name),testnet:testnet,rootPassphraseRequired:rootPassphraseRequired,childPassphraseRequired:!childPassphrase.isEmpty,profile:testnet || !childPassphrase.isEmpty ? "generic-bip39-bip84-en12-v1" : "bluewallet-bip84-en12-v1",childFingerprint:child.fingerprint,references:child.references)
        var next = expected; next.nextIndex += 1; next.records.append(r); return try save(next,expected:expected)
    }
    public func restore(_ data: Data) throws -> DerivedRegistry {
        Self.lock.lock(); defer { Self.lock.unlock() }; let current = try load()
        return try save(current.merging(DerivedRegistry.decode(data,walletId:parent.walletId)),expected:current)
    }
}
public func derivedRecoveryCard(parent: WalletDerivation, record r: DerivedWalletRecord) throws -> String {
    """
    WalletManager derived wallet recovery card
    \(r.name)
    Parent fingerprint: \(try parent.fingerprint)
    Parent passphrase required: \(r.rootPassphraseRequired)
    \(r.path) · English · 12 words
    \(r.testnet ? "Testnet" : "Mainnet") · BIP84 account 0
    Child fingerprint: \(r.childFingerprint)
    Child passphrase required (independent): \(r.childPassphraseRequired)
    \(r.references.enumerated().map { "m/84'/\(r.testnet ? 1 : 0)'/0'/0/\($0.offset) \($0.element)" }.joined(separator:"\n"))
    Profile: \(r.profile)
    Keep private. No words or passphrases included. Does not replace backups. Parent and parameters can recreate this child. Archiving does not revoke it.
    """
}
