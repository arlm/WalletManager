package br.com.alexandremarcondes.walletmanager.bitcoin

import br.com.alexandremarcondes.walletmanager.data.MAX_SATOSHIS
import org.json.JSONObject
import java.net.URI
import java.net.HttpURLConnection

/** Snapshots are session-local and never imported as evidence of current funds. */
data class AddressActivity(val address: String, val branch: Int, val index: Int, val confirmed: Long, val unconfirmed: Long, val received: Long, val pendingReceived: Long, val pending: Boolean, val used: Boolean)
data class ChainSnapshot(val endpoint: String, val tip: String, val height: Int, val checkedAt: Long, val confirmed: Long, val unconfirmed: Long, val pending: Boolean, val rows: List<AddressActivity>) {
    fun canClose(openInvoices: Int, now: Long = System.currentTimeMillis()): Boolean = now >= checkedAt && now - checkedAt < 60000 && confirmed == 0L && unconfirmed == 0L && !pending && openInvoices == 0
}
object ChainReader {
    val genesis = listOf("000000000019d6689c085ae165831e934ff763ae46a2a6c172b3f1b60a8ce26f", "000000000933ea01ad0ee984209779baaec3ced90fa3f408719526f8d77f4943")
    fun endpoint(text: String): String {
        val url = URI(text)
        require(url.scheme == "https" && url.host != null && url.userInfo == null && url.query == null && url.fragment == null) { "Use an HTTPS Esplora endpoint without credentials or query." }
        return text.trimEnd('/')
    }
    fun stats(data: String, address: String, branch: Int, index: Int): AddressActivity {
        val obj = JSONObject(data); require(obj.getString("address") == address)
        val chain = obj.getJSONObject("chain_stats"); val mem = obj.getJSONObject("mempool_stats")
        fun number(o: JSONObject, field: String): Long {
            val raw = o.get(field); require(raw is Number)
            val d = raw.toDouble(); require(d.isFinite() && d >= 0 && d <= 9007199254740991 && d == d.toLong().toDouble())
            return d.toLong()
        }
        val funded = number(chain,"funded_txo_sum"); val spent = number(chain,"spent_txo_sum")
        val pendingFunded = number(mem,"funded_txo_sum"); val pendingSpent = number(mem,"spent_txo_sum")
        val confirmed = funded - spent; val unconfirmed = pendingFunded - pendingSpent
        require(confirmed in 0..MAX_SATOSHIS && confirmed + unconfirmed in 0..MAX_SATOSHIS && unconfirmed in -MAX_SATOSHIS..MAX_SATOSHIS)
        val count = number(chain,"tx_count"); val pendingCount = number(mem,"tx_count")
        return AddressActivity(address, branch, index, confirmed, unconfirmed, funded, pendingFunded, pendingCount > 0, count + pendingCount > 0)
    }
    /** Call on an IO dispatcher, never on the UI thread. Aggregate stats do not need tx pagination. */
    fun scan(pair: List<WatchDescriptor>, endpoint: String, through: List<Int>, lookahead: Int = 20, get: (String) -> String = ::request): ChainSnapshot {
        val base = endpoint(endpoint)
        require(lookahead in 1..100 && pair.size == 2 && through.size == 2 && through.all { it in 0..1979 })
        fun fetch(path: String): String { check(!Thread.currentThread().isInterrupted); return get("$base/$path").also { check(!Thread.currentThread().isInterrupted); require(it.length <= 100000) } }
        require(fetch("block-height/0").trim() == genesis[if (pair[0].testnet) 1 else 0]) { "Server belongs to a different network." }
        val tip = fetch("blocks/tip/hash").trim(); require(tip.matches(Regex("[0-9a-f]{64}")))
        val heightText = fetch("blocks/tip/height").trim(); require(heightText.matches(Regex("0|[1-9][0-9]*")))
        val height = requireNotNull(heightText.toIntOrNull()); require(height >= 0)
        val rows = mutableListOf<AddressActivity>()
        for (branch in 0..1) {
            var gap = 0; var index = 0
            while (index < 2000 && (index <= through[branch] || gap < lookahead)) {
                val address = pair[branch].address(index)
                val row = stats(fetch("address/$address"), address, branch, index)
                rows += row; gap = if (row.used) 0 else gap + 1; index++
            }
            require(gap >= lookahead && index > through[branch]) { "Discovery limit reached. Balance is incomplete." }
        }
        require(fetch("blocks/tip/hash").trim() == tip) { "Chain tip changed. Synchronize again." }
        var received = 0L
        rows.filter { it.branch == 0 }.forEach { require(received <= 9007199254740991L - it.received) { "Invalid aggregate receipts." }; received += it.received }
        val confirmed = rows.sumOf { it.confirmed }; val unconfirmed = rows.sumOf { it.unconfirmed }
        require(confirmed <= MAX_SATOSHIS)
        return ChainSnapshot(base, tip, height, System.currentTimeMillis(), confirmed, unconfirmed, rows.any { it.pending }, rows)
    }
    private fun request(url: String): String {
        repeat(3) { attempt ->
            val connection = URI(url).toURL().openConnection() as HttpURLConnection
            try {
                connection.connectTimeout = 15000; connection.readTimeout = 15000
                connection.instanceFollowRedirects = false; connection.useCaches = false
                val status = connection.responseCode
                if (status == 429 && attempt < 2) {
                    val seconds = (connection.getHeaderField("Retry-After")?.toLongOrNull() ?: (30L * (attempt + 1))).coerceIn(0,60)
                    connection.disconnect()
                    Thread.sleep(seconds * 1000)
                    return@repeat
                }
                require(status == 200) { "Chain service HTTP $status. Balance unknown." }
                return connection.inputStream.use { input ->
                    val bytes = java.io.ByteArrayOutputStream(); val buffer = ByteArray(4096)
                    var count = input.read(buffer)
                    while (count >= 0) { require(bytes.size() + count <= 100000); bytes.write(buffer,0,count); count = input.read(buffer) }
                    bytes.toString("UTF-8")
                }
            } finally { connection.disconnect() }
        }
        error("Chain service unavailable. Balance unknown.")
    }
}
