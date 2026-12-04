package br.com.alexandremarcondes.walletmanager.data

import org.json.JSONArray
import org.json.JSONObject

/** Versioned public metadata. Unknown fields are rejected, never silently copied to disk. */
internal object AccountMetadata {
    fun encode(walletId: String, network: String, accounts: List<WalletAccount>): String = JSONObject()
        .put("format", "walletmanager-accounts").put("version", if (accounts.any { it.workflow != null }) 2 else 1).put("walletId", walletId)
        .put("network", network).put("accounts", JSONArray().also { array -> accounts.forEach { account ->
            array.put(JSONObject().put("index", account.index).put("name", account.name)
                .put("nextAddressIndex", account.nextAddressIndex).put("recent", JSONArray().also { rows ->
                    account.recent.forEach { rows.put(JSONObject().put("index", it.index).put("label", it.label)) }
                }).also { if (account.workflow != null) it.put("workflow", account.workflow.json()) })
        } }).toString().also { require(it.toByteArray().size <= 8_000_000) { "Metadata file is too large." } }

    fun decode(raw: String, walletId: String, network: String): List<WalletAccount> {
        require(raw.toByteArray().size <= 8_000_000) { "Metadata file is too large." }
        val doc = JSONObject(raw)
        keys(doc, setOf("format", "version", "walletId", "network", "accounts"))
        require(doc.getString("format") == "walletmanager-accounts" && number(doc, "version") in 1..2)
        require(doc.getString("walletId") == walletId && doc.getString("network") == network) {
            "Metadata belongs to a different wallet, passphrase or network."
        }
        return decodeAccounts(doc.getJSONArray("accounts")).also { rows ->
            require((number(doc, "version") == 2) == rows.any { it.workflow != null })
        }
    }

    fun merge(current: List<WalletAccount>, incoming: List<WalletAccount>): List<WalletAccount> {
        require(current.size <= 1000 && incoming.size <= 1000)
        require(current.map { it.index }.distinct().size == current.size && incoming.map { it.index }.distinct().size == incoming.size)
        val result = current.associateBy { it.index }.toMutableMap()
        incoming.forEach { item ->
            val old = result[item.index]
            result[item.index] = if (old == null) item else {
                val records = old.recent.associateBy { it.index }.toMutableMap()
                item.recent.forEach { record ->
                    require(records[record.index] == null || records[record.index] == record) { "Conflicting address label." }
                    records[record.index] = record
                }
                old.copy(workflow = old.workflow?.merge(item.workflow) ?: item.workflow, nextAddressIndex = maxOf(old.nextAddressIndex, item.nextAddressIndex), recent = records.values.sortedBy { it.index })
            }
        }
        require(result.size <= 1000)
        return result.values.sortedBy { it.index }
    }
}

private fun keys(obj: JSONObject, allowed: Set<String>) = require(obj.keys().asSequence().toSet() == allowed)
private fun number(obj: JSONObject, name: String): Int {
    val value = obj.get(name)
    require(value is Number)
    val numeric = value.toDouble()
    require(numeric.isFinite() && numeric >= 0 && numeric <= Int.MAX_VALUE && numeric == numeric.toInt().toDouble())
    return numeric.toInt()
}
internal fun decodeAccounts(array: JSONArray): List<WalletAccount> {
    require(array.length() <= 1000)
    return List(array.length()) { i ->
        val item = array.getJSONObject(i)
        keys(item, setOf("index", "name", "nextAddressIndex", "recent") + if (item.has("workflow")) setOf("workflow") else emptySet())
        val recent = item.getJSONArray("recent")
        require(recent.length() <= 100000)
        require(item.get("name") is String)
        val name = item.getString("name")
        require(name == name.cleanLabel())
        WalletAccount(number(item, "index"), name, number(item, "nextAddressIndex"), List(recent.length()) { j ->
            val record = recent.getJSONObject(j)
            keys(record, setOf("index", "label"))
            require(record.get("label") is String)
            val label = record.getString("label")
            require(label == label.cleanLabel())
            ReceiveRecord(number(record, "index"), label)
        }, if (item.has("workflow")) ProjectWorkflow.decode(item.getJSONObject("workflow")) else null)
    }.also { require(it.map { account -> account.index }.distinct().size == it.size) }
}
