import Foundation

public let maximumSatoshis: Int64 = 2_100_000_000_000_000
public func parseSatoshis(_ text: String) throws -> Int64 {
    guard text.range(of: #"^(0|[1-9][0-9]{0,15})$"#, options: .regularExpression) != nil,
          let value = Int64(text), (0...maximumSatoshis).contains(value) else {
        throw DerivationError.invalid("Enter whole satoshis within the bitcoin supply.")
    }
    return value
}
public struct ProjectInvoice: Codable, Equatable, Sendable, Identifiable {
    public let index: Int
    public let label: String
    public let amountSats: Int64?
    public let createdAt: Int64
    public var state: String
    public var id: Int { index }
    public init(index: Int, label: String, amountSats: Int64?, createdAt: Int64, state: String = "open") {
        self.index = index; self.label = label; self.amountSats = amountSats; self.createdAt = createdAt; self.state = state
    }
    // Encode an explicit null so the public schema is identical on every platform.
    public func encode(to encoder: Encoder) throws {
        var c = encoder.container(keyedBy: CodingKeys.self)
        try c.encode(index, forKey: .index); try c.encode(label, forKey: .label)
        try c.encode(amountSats, forKey: .amountSats); try c.encode(createdAt, forKey: .createdAt); try c.encode(state, forKey: .state)
    }
    public func paymentState(_ row: AddressActivity?) -> String {
        guard let row else { return "unknown" }
        if row.pendingReceived > 0 { return "unconfirmed" }
        if row.received == 0 { return "not observed" }
        guard let amountSats else { return "confirmed" }
        if row.received == amountSats { return "confirmed" }
        return row.received < amountSats ? "partial" : "excess"
    }
    public func uri(address: String) -> String {
        guard let sats = amountSats else { return "bitcoin:\(address)" }
        return "bitcoin:\(address)?amount=\(sats / 100_000_000).\(String(format: "%08lld", sats % 100_000_000))"
    }
}
public struct ProjectWorkflow: Codable, Equatable, Sendable {
    public var project: Bool
    public var invoices: [ProjectInvoice]
    public init(invoices: [ProjectInvoice] = []) { project = true; self.invoices = invoices }
    public func validate(account: WalletAccount) throws {
        let labels = account.recent.reduce(into: [Int: String]()) { $0[$1.index] = $1.label }
        guard project, invoices.count <= 100000, Set(invoices.map(\.index)).count == invoices.count,
              invoices.allSatisfy({ i in
                  i.index >= 0 && i.index < account.nextAddressIndex && i.label == cleanLabel(i.label) &&
                  labels[i.index] == i.label &&
                  (0...9_007_199_254_740_991).contains(i.createdAt) &&
                  (i.amountSats == nil || (0...maximumSatoshis).contains(i.amountSats!)) &&
                  ["open", "cancelled", "expired", "archived"].contains(i.state)
              }) else { throw DerivationError.invalid("Invalid project or invoice.") }
    }
    public func preserves(_ old: ProjectWorkflow?) -> Bool {
        guard let old else { return true }
        return old.invoices.allSatisfy { i in invoices.contains { n in n.index == i.index && n.label == i.label && n.amountSats == i.amountSats && n.createdAt == i.createdAt } }
    }
    public func merging(_ other: ProjectWorkflow?) throws -> ProjectWorkflow {
        guard let other else { return self }
        var rows = Dictionary(uniqueKeysWithValues: invoices.map { ($0.index, $0) })
        for i in other.invoices {
            guard rows[i.index] == nil || rows[i.index] == i else { throw DerivationError.invalid("Conflicting invoice.") }
            rows[i.index] = i
        }
        return ProjectWorkflow(invoices: rows.values.sorted { $0.index < $1.index })
    }
}
extension WalletAccount {
    public func invoicing(engine: WalletDerivation, testnet: Bool, label: String, amount: String, createdAt: Int64 = Int64(Date().timeIntervalSince1970 * 1000)) throws -> (WalletAccount, String) {
        var (next, address) = try issuing(engine: engine, testnet: testnet, label: label)
        let invoice = ProjectInvoice(index: nextAddressIndex, label: cleanLabel(label), amountSats: amount.isEmpty ? nil : try parseSatoshis(amount), createdAt: createdAt)
        next.workflow = ProjectWorkflow(invoices: (workflow?.invoices ?? []) + [invoice])
        try next.validate()
        return (next, address)
    }
    public func exportLabels(engine: WalletDerivation, testnet: Bool) throws -> String {
        try recent.map { record in
            let address = try engine.derive(path: "\(Self.path(index, testnet))/0/\(record.index)", testnet: testnet).native
            let data = try JSONSerialization.data(withJSONObject: ["type": "addr", "ref": address, "label": record.label], options: [.sortedKeys, .withoutEscapingSlashes])
            return String(decoding: data, as: UTF8.self)
        }.joined(separator: "\n")
    }
}
