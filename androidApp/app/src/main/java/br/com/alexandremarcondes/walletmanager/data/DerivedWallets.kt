package br.com.alexandremarcondes.walletmanager.data

import android.content.Context
import android.util.AtomicFile
import br.com.alexandremarcondes.walletmanager.bitcoin.WalletDerivation
import org.json.JSONArray
import org.json.JSONObject
import java.io.File

/** Public metadata only. One parent namespace across networks; no secret persistence. */
data class DerivedWalletRecord(val index: Int, val name: String, val testnet: Boolean,
    val rootPassphraseRequired: Boolean, val childPassphraseRequired: Boolean,
    val childFingerprint: String, val references: List<String>) {
    val profile get() = if(testnet || childPassphraseRequired) "generic-bip39-bip84-en12-v1" else "bluewallet-bip84-en12-v1"
    val path get() = "m/83696968'/39'/0'/12'/$index'"
    fun json() = JSONObject().put("index", index).put("name", name).put("testnet", testnet)
        .put("rootPassphraseRequired", rootPassphraseRequired).put("childPassphraseRequired", childPassphraseRequired)
        .put("profile", profile).put("childFingerprint", childFingerprint).put("references", JSONArray(references))
}
data class DerivedRegistry(val walletId: String, val nextIndex: Long = 0, val records: List<DerivedWalletRecord> = emptyList()) {
    fun encode(): String = JSONObject().put("format", "walletmanager-bip85").put("version", 1).put("walletId", walletId)
        .put("nextIndex", nextIndex).put("records", JSONArray().also { a -> records.forEach { a.put(it.json()) } }).toString()
    companion object {
        fun decode(raw: String, walletId: String): DerivedRegistry {
            require(raw.toByteArray().size <= 1_000_000)
            val d = JSONObject(raw)
            exact(d, setOf("format", "version", "walletId", "nextIndex", "records"))
            require(d.get("format") == "walletmanager-bip85" && number(d,"version") == 1L && d.get("walletId") == walletId && Regex("[0-9a-f]{64}").matches(walletId))
            val next = number(d,"nextIndex"); require(next in 0..0x80000000L)
            val a = d.getJSONArray("records"); require(a.length() <= 1000)
            val records = (0 until a.length()).map { i ->
                val r = a.getJSONObject(i)
                exact(r, setOf("index","name","testnet","rootPassphraseRequired","childPassphraseRequired","profile","childFingerprint","references"))
                val index = number(r,"index"); require(index in 0 until next)
                val name = r.get("name") as String; require(name.isNotEmpty() && name == name.cleanLabel())
                val testnet = r.get("testnet") as Boolean
                val fingerprint = r.get("childFingerprint") as String; require(Regex("[0-9a-f]{8}").matches(fingerprint))
                require(r.get("profile") == if(testnet || r.get("childPassphraseRequired") as Boolean) "generic-bip39-bip84-en12-v1" else "bluewallet-bip84-en12-v1")
                val refs = r.getJSONArray("references"); require(refs.length() == 3)
                val addresses = (0..2).map { refs.get(it) as String }
                require(addresses.all { Regex("${if(testnet) "tb" else "bc"}1q[023456789acdefghjklmnpqrstuvwxyz]{38}").matches(it) })
                DerivedWalletRecord(index.toInt(),name,testnet,r.get("rootPassphraseRequired") as Boolean,r.get("childPassphraseRequired") as Boolean,fingerprint,addresses)
            }
            require(records.map { it.index }.distinct().size == records.size)
            return DerivedRegistry(walletId,next,records)
        }
        private fun exact(d: JSONObject, fields: Set<String>) { require(d.keys().asSequence().toSet() == fields) }
        private fun number(d: JSONObject, key: String): Long { val v = d.get(key); require(v is Number && v.toDouble().isFinite() && v.toDouble() == v.toLong().toDouble()); return v.toLong() }
    }
    fun merge(other: DerivedRegistry): DerivedRegistry {
        require(walletId == other.walletId)
        val all = records.associateBy { it.index }.toMutableMap()
        other.records.forEach { r -> require(all[r.index] == null || all[r.index] == r); all[r.index] = r }
        return decode(copy(nextIndex = maxOf(nextIndex,other.nextIndex),records = all.values.sortedBy { it.index }).encode(),walletId)
    }
}
data class RecreatedChild(val mnemonic: String, val fingerprint: String, val references: List<String>)
fun recreateChild(parent: WalletDerivation, index: Int, testnet: Boolean, passphrase: String = ""): RecreatedChild {
    require(index >= 0)
    val child = parent.child(index = index.toLong())
    val seed = WalletDerivation.bip39Seed(child.mnemonic.split(' '),passphrase)
    val engine = try { WalletDerivation(seed) } finally { seed.fill(0) }
    return RecreatedChild(child.mnemonic,engine.fingerprint,(0..2).map { engine.derive("m/84'/${if(testnet) 1 else 0}'/0'/0/$it",testnet).native })
}
class DerivedWalletStore(context: Context, private val parent: WalletDerivation) {
    private val file = AtomicFile(File(File(context.noBackupFilesDir,"derived_wallets_v1").apply { mkdirs() }, "${parent.walletId}.json"))
    fun load(): DerivedRegistry = synchronized(lock) {
        if (!file.baseFile.exists() && !File(file.baseFile.path + ".bak").exists()) DerivedRegistry(parent.walletId)
        else { require(file.baseFile.length() <= 1_000_000); DerivedRegistry.decode(file.openRead().bufferedReader().use { it.readText() },parent.walletId) }
    }
    private fun save(expected: DerivedRegistry, next: DerivedRegistry): DerivedRegistry = synchronized(lock) {
        require(load() == expected) { "Metadata changed. Reopen this screen." }
        val raw = next.encode(); DerivedRegistry.decode(raw,parent.walletId)
        val out = file.startWrite()
        try { out.write(raw.toByteArray()); file.finishWrite(out) } catch (e: Exception) { file.failWrite(out); throw e }
        require(load() == next); next
    }
    fun reserve(expected: DerivedRegistry, name: String, testnet: Boolean, rootPassphrase: Boolean, childPassphrase: String): DerivedRegistry = synchronized(lock) {
        require(expected.nextIndex <= Int.MAX_VALUE && expected.records.size < 1000 && name.cleanLabel().isNotBlank())
        val index = expected.nextIndex.toInt()
        val child = recreateChild(parent,index,testnet,childPassphrase)
        val record = DerivedWalletRecord(index,name.cleanLabel(),testnet,rootPassphrase,childPassphrase.isNotEmpty(),child.fingerprint,child.references)
        save(expected,expected.copy(nextIndex = expected.nextIndex + 1,records = expected.records + record))
    }
    fun import(raw: String): DerivedRegistry = synchronized(lock) { val current = load(); save(current,current.merge(DerivedRegistry.decode(raw,parent.walletId))) }
    companion object { private val lock = Any() }
}
fun derivedRecoveryCard(parent: WalletDerivation, r: DerivedWalletRecord): String = """
WalletManager derived wallet recovery card
${r.name}
Parent fingerprint: ${parent.fingerprint}
Parent passphrase required: ${r.rootPassphraseRequired}
${r.path} · English · 12 words
${if(r.testnet) "Testnet" else "Mainnet"} · BIP84 account 0
Child fingerprint: ${r.childFingerprint}
Child passphrase required (independent): ${r.childPassphraseRequired}
${r.references.mapIndexed { i,a -> "m/84'/${if(r.testnet) 1 else 0}'/0'/0/$i $a" }.joinToString("\n")}
Profile: ${r.profile}
Keep private. No words or passphrases included. Does not replace backups. Parent and parameters can recreate this child. Archiving does not revoke it.
""".trimIndent()
