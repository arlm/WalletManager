package br.com.alexandremarcondes.walletmanager.data

import br.com.alexandremarcondes.walletmanager.bitcoin.Bip32
import br.com.alexandremarcondes.walletmanager.bitcoin.BitcoinNetwork
import org.json.JSONArray
import org.json.JSONObject

/** Public invoice metadata. Amounts are integer satoshis; payment is unknown offline. */
data class ProjectInvoice(val index: Int, val label: String, val amountSats: Long?, val createdAt: Long, val state: String = "open") {
    init {
        require(index >= 0 && label == label.cleanLabel() && createdAt >= 0)
        require(amountSats == null || amountSats in 0..MAX_SATOSHIS)
        require(state in setOf("open", "cancelled", "expired", "archived"))
    }
    fun paymentState(row: br.com.alexandremarcondes.walletmanager.bitcoin.AddressActivity?): String = when {
        row == null -> "unknown"
        row.pendingReceived > 0 -> "unconfirmed"
        row.received == 0L -> "not observed"
        amountSats == null || row.received == amountSats -> "confirmed"
        row.received < amountSats -> "partial"
        else -> "excess"
    }
    fun uri(address: String): String = "bitcoin:$address" + (amountSats?.let { "?amount=${it / 100000000}.${(it % 100000000).toString().padStart(8, '0')}" } ?: "")
    internal fun json(): JSONObject = JSONObject().put("index", index).put("label", label)
        .put("amountSats", amountSats ?: JSONObject.NULL).put("createdAt", createdAt).put("state", state)
}
const val MAX_SATOSHIS = 2100000000000000L
fun parseSatoshis(value: String): Long {
    require(value.matches(Regex("0|[1-9][0-9]{0,15}"))) { "Enter whole satoshis." }
    return requireNotNull(value.toLongOrNull()).also { require(it in 0..MAX_SATOSHIS) { "Invalid bitcoin amount." } }
}
data class ProjectWorkflow(val project: Boolean = true, val invoices: List<ProjectInvoice> = emptyList()) {
    fun validate(account: WalletAccount) {
        val labels = account.recent.associate { it.index to it.label }
        require(project && invoices.size <= 100000 && invoices.map { it.index }.distinct().size == invoices.size)
        require(invoices.all { i -> i.index < account.nextAddressIndex && labels[i.index] == i.label })
    }
    internal fun json(): JSONObject = JSONObject().put("project", project).put("invoices", JSONArray().also { a -> invoices.forEach { a.put(it.json()) } })
    fun preserves(old: ProjectWorkflow?): Boolean = old == null || old.invoices.all { i -> invoices.any { it.copy(state = i.state) == i } }
    fun merge(other: ProjectWorkflow?): ProjectWorkflow {
        if (other == null) return this
        val result = invoices.associateBy { it.index }.toMutableMap()
        other.invoices.forEach { require(result[it.index] == null || result[it.index] == it) { "Conflicting invoice." }; result[it.index] = it }
        return copy(invoices = result.values.sortedBy { it.index })
    }
    companion object {
        internal fun decode(obj: JSONObject): ProjectWorkflow {
            require(obj.keys().asSequence().toSet() == setOf("project", "invoices") && obj.get("project") == true)
            val rows = obj.getJSONArray("invoices"); require(rows.length() <= 100000)
            return ProjectWorkflow(invoices = List(rows.length()) { n ->
                val i = rows.getJSONObject(n)
                require(i.keys().asSequence().toSet() == setOf("index", "label", "amountSats", "createdAt", "state"))
                fun number(key: String, max: Long): Long {
                    val raw = i.get(key); require(raw is Number)
                    val d = raw.toDouble(); require(d.isFinite() && d >= 0 && d <= max && d == d.toLong().toDouble())
                    return d.toLong()
                }
                require(i.get("label") is String && i.get("state") is String)
                ProjectInvoice(number("index", Int.MAX_VALUE.toLong()).toInt(), i.getString("label"),
                    if (i.isNull("amountSats")) null else number("amountSats", MAX_SATOSHIS), number("createdAt", 9007199254740991), i.getString("state"))
            })
        }
    }
}
fun WalletAccount.invoice(wallet: Bip32, network: BitcoinNetwork, label: String, amount: String, createdAt: Long = System.currentTimeMillis()): Pair<WalletAccount, String> {
    val (issued, address) = issue(wallet, network, label)
    val invoice = ProjectInvoice(nextAddressIndex, label.cleanLabel(), if (amount.isEmpty()) null else parseSatoshis(amount), createdAt)
    val next = issued.copy(workflow = ProjectWorkflow(invoices = (workflow?.invoices ?: emptyList()) + invoice))
    return next to address
}
fun WalletAccount.exportLabels(wallet: Bip32, network: BitcoinNetwork): String = recent.joinToString("\n") {
    JSONObject().put("type", "addr").put("ref", wallet.receiveAddress(network, index, it.index)).put("label", it.label).toString()
}
