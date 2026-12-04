package br.com.alexandremarcondes.walletmanager.data

import android.content.Context
import android.util.AtomicFile
import br.com.alexandremarcondes.walletmanager.bitcoin.ChainReader
import br.com.alexandremarcondes.walletmanager.bitcoin.WatchDescriptor
import org.json.JSONObject
import org.json.JSONArray
import java.io.File

internal class WatchAccountStore(context: Context, private val testnet: Boolean) {
    private val base = File(context.noBackupFilesDir, "watch-${if (testnet) "testnet" else "mainnet"}.json")
    private val file = AtomicFile(base)
    fun load(): String? = synchronized(lock) {
        if (!base.exists() && !File(base.path + ".bak").exists()) null else file.readFully().decodeToString().also { validate(it, testnet) }
    }
    fun save(expected: String?, raw: String) = synchronized(lock) {
        check(load() == expected) { "Watch account changed. Reopen this screen." }; val next = validate(raw, testnet)
        if (expected != null) {
            val old = validate(expected, testnet)
            if (old.getString("receive") == next.getString("receive") && old.getString("change") == next.getString("change")) {
                repeat(2) { require(next.getJSONArray("through").getInt(it) >= old.getJSONArray("through").getInt(it)) { "Known discovery indices cannot decrease." } }
            }
        }
        val stream = file.startWrite()
        try { stream.write(raw.toByteArray()); stream.fd.sync(); file.finishWrite(stream) } catch (e: Exception) { file.failWrite(stream); throw e }
        check(file.readFully().decodeToString() == raw) { "Could not verify metadata write." }
    }
    companion object {
        private val lock = Any()
        fun validate(raw: String, testnet: Boolean): JSONObject {
            require(raw.toByteArray().size <= 10000)
            val doc = JSONObject(raw)
            val version = (doc.opt("version") as? Number)?.toDouble()
            val fields = setOf("format","version","network","receive","change","through","budget","endpoint","archived","archiveReason")
            require(doc.keys().asSequence().toSet() == if (version == 2.0) fields + "lookahead" else fields)
            require(doc.get("format") == "walletmanager-watch" && (version == 1.0 || version == 2.0) && doc.get("network") == if (testnet) "testnet" else "mainnet")
            for (field in listOf("receive","change","endpoint","archiveReason")) require(doc.get(field) is String)
            require(doc.get("archived") is Boolean)
            WatchDescriptor.pair(doc.getString("receive"), doc.getString("change"), testnet)
            val through = doc.getJSONArray("through"); require(through.length() == 2)
            repeat(2) { val n = through.get(it); require(n is Number && n.toDouble() >= 0 && n.toDouble() <= 1979 && n.toDouble() == n.toInt().toDouble()) }
            if (!doc.isNull("budget")) { require(doc.get("budget") is String); parseSatoshis(doc.getString("budget")) }
            if (doc.getString("endpoint").isNotEmpty()) ChainReader.endpoint(doc.getString("endpoint"))
            require(doc.getString("archiveReason").codePointCount(0,doc.getString("archiveReason").length) <= 200)
            require(!doc.getBoolean("archived") || doc.getString("archiveReason").isNotBlank())
            if (version == 1.0) doc.put("version",2).put("lookahead",20)
            val count = doc.get("lookahead")
            require(count is Number && count.toDouble() == count.toInt().toDouble() && count.toInt() in 1..100)
            return doc
        }
        fun encode(testnet: Boolean, receive: String, change: String, through: List<Int>, budget: String, endpoint: String, archived: Boolean, reason: String, lookahead: Int = 20): String = JSONObject()
            .put("format","walletmanager-watch").put("version",2).put("lookahead",lookahead).put("network",if (testnet) "testnet" else "mainnet")
            .put("receive",receive.trim()).put("change",change.trim()).put("through",JSONArray(through))
            .put("budget",if (budget.isEmpty()) JSONObject.NULL else budget).put("endpoint",endpoint)
            .put("archived",archived).put("archiveReason",reason).toString().also { validate(it,testnet) }
    }
}
