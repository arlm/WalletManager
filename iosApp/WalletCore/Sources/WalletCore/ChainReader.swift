import Foundation

public struct AddressActivity: Sendable {
    public let address: String
    public let branch: Int, index: Int
    public let confirmed: Int64, unconfirmed: Int64, received: Int64, pendingReceived: Int64
    public let pending: Bool, used: Bool
}
public struct ChainSnapshot: Sendable {
    public let endpoint: String, tip: String
    public let height: Int, checkedAt: Date
    public let confirmed: Int64, unconfirmed: Int64
    public let pending: Bool
    public let rows: [AddressActivity]
    public func canClose(openInvoices: Int, now: Date = Date()) -> Bool {
        let age = now.timeIntervalSince(checkedAt)
        return age >= 0 && age < 60 && confirmed == 0 && unconfirmed == 0 && !pending && openInvoices == 0
    }
}
public enum ChainReader {
    public static let genesis = ["000000000019d6689c085ae165831e934ff763ae46a2a6c172b3f1b60a8ce26f", "000000000933ea01ad0ee984209779baaec3ced90fa3f408719526f8d77f4943"]
    public static func endpoint(_ text: String) throws -> URL {
        guard let url = URL(string: text), url.scheme == "https", url.host != nil, url.user == nil, url.password == nil, url.query == nil, url.fragment == nil else { throw DerivationError.invalid("Use an HTTPS Esplora endpoint without credentials or query.") }
        return url
    }
    public static func stats(_ data: Data, address: String, branch: Int, index: Int) throws -> AddressActivity {
        guard let object = try JSONSerialization.jsonObject(with: data) as? [String: Any], object["address"] as? String == address,
              let chain = object["chain_stats"] as? [String: Any], let mem = object["mempool_stats"] as? [String: Any] else { throw DerivationError.invalid("Invalid address response.") }
        func number(_ o: [String: Any], _ field: String) throws -> Int64 {
            guard let n = o[field] as? NSNumber, CFGetTypeID(n) != CFBooleanGetTypeID(), n.doubleValue >= 0, n.doubleValue <= 9_007_199_254_740_991, n.doubleValue == Double(n.int64Value) else { throw DerivationError.invalid("Invalid chain amount.") }
            return n.int64Value
        }
        let funded = try number(chain,"funded_txo_sum"), spent = try number(chain,"spent_txo_sum"), pendingFunded = try number(mem,"funded_txo_sum"), pendingSpent = try number(mem,"spent_txo_sum")
        let confirmed = funded - spent, unconfirmed = pendingFunded - pendingSpent
        guard (0...maximumSatoshis).contains(confirmed), (0...maximumSatoshis).contains(confirmed + unconfirmed), (-maximumSatoshis...maximumSatoshis).contains(unconfirmed) else { throw DerivationError.invalid("Invalid chain balance.") }
        let chainCount = try number(chain,"tx_count"), memCount = try number(mem,"tx_count")
        return AddressActivity(address: address, branch: branch, index: index, confirmed: confirmed, unconfirmed: unconfirmed, received: funded, pendingReceived: pendingFunded, pending: memCount > 0, used: chainCount + memCount > 0)
    }
    public static func scan(pair: [WatchDescriptor], endpoint text: String, through: [Int], lookahead: Int = 20, get: (@Sendable (URL) async throws -> Data)? = nil) async throws -> ChainSnapshot {
        let base = try endpoint(text)
        guard (1...100).contains(lookahead), pair.count == 2, through.count == 2, through.allSatisfy({ (0...1979).contains($0) }) else { throw DerivationError.invalid("Use scan indices from 0 to 1979.") }
        let request: @Sendable (URL) async throws -> Data = get ?? { url in
            var req = URLRequest(url: url, cachePolicy: .reloadIgnoringLocalAndRemoteCacheData, timeoutInterval: 15)
            req.httpShouldHandleCookies = false
            for attempt in 0..<3 {
                let (data, response) = try await URLSession.shared.data(for: req)
                guard let http = response as? HTTPURLResponse, http.url == url, data.count <= 100000 else { throw DerivationError.invalid("Chain response invalid or redirected. Balance unknown.") }
                if http.statusCode == 429 && attempt < 2 {
                    let header = http.value(forHTTPHeaderField: "Retry-After") ?? ""
                    let retry = header.allSatisfy(\.isNumber) ? Double(header) : nil
                    let seconds = min(60, max(0, retry ?? Double(30 * (attempt + 1))))
                    try await Task.sleep(nanoseconds: UInt64(seconds * 1_000_000_000))
                    continue
                }
                guard http.statusCode == 200 else { throw DerivationError.invalid("Chain service HTTP \(http.statusCode). Balance unknown.") }
                return data
            }
            throw DerivationError.invalid("Chain service unavailable. Balance unknown.")
        }
        func fetch(_ path: String) async throws -> Data { try Task.checkCancellation(); let data = try await request(base.appendingPathComponent(path)); try Task.checkCancellation(); return data }
        func string(_ path: String) async throws -> String { String(decoding: try await fetch(path), as: UTF8.self).trimmingCharacters(in: .whitespacesAndNewlines) }
        guard try await string("block-height/0") == genesis[pair[0].testnet ? 1 : 0] else { throw DerivationError.invalid("Server belongs to a different network.") }
        let tip = try await string("blocks/tip/hash")
        let heightText = try await string("blocks/tip/height")
        guard heightText.range(of: #"^(0|[1-9][0-9]*)$"#, options: .regularExpression) != nil, tip.range(of: #"^[a-f0-9]{64}$"#, options: .regularExpression) != nil,
              let height = Int(heightText), height >= 0 else { throw DerivationError.invalid("Invalid chain tip.") }
        var rows: [AddressActivity] = []
        for branch in 0...1 {
            var gap = 0, index = 0
            while index < 2000 && (index <= through[branch] || gap < lookahead) {
                let address = try pair[branch].address(index)
                let row = try stats(await fetch("address/\(address)"), address: address, branch: branch, index: index)
                rows.append(row); gap = row.used ? 0 : gap + 1; index += 1
            }
            guard gap >= lookahead, index > through[branch] else { throw DerivationError.invalid("Discovery limit reached. Balance is incomplete.") }
        }
        guard try await string("blocks/tip/hash") == tip else { throw DerivationError.invalid("Chain tip changed. Synchronize again.") }
        var received: Int64 = 0
        for row in rows where row.branch == 0 {
            guard received <= 9_007_199_254_740_991 - row.received else { throw DerivationError.invalid("Invalid aggregate receipts.") }
            received += row.received
        }
        let confirmed = rows.reduce(Int64(0)) { $0 + $1.confirmed }, unconfirmed = rows.reduce(Int64(0)) { $0 + $1.unconfirmed }
        guard confirmed <= maximumSatoshis else { throw DerivationError.invalid("Invalid aggregate balance.") }
        return ChainSnapshot(endpoint: text, tip: tip, height: height, checkedAt: Date(), confirmed: confirmed, unconfirmed: unconfirmed, pending: rows.contains { $0.pending }, rows: rows)
    }
}
