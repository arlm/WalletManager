package br.com.alexandremarcondes.walletmanager.bitcoin

import java.math.BigInteger
import java.nio.ByteBuffer
import java.security.MessageDigest
import javax.crypto.Mac
import javax.crypto.spec.SecretKeySpec
import org.bouncycastle.crypto.ec.CustomNamedCurves
import org.bouncycastle.crypto.digests.RIPEMD160Digest

/** Deliberately limited to public BIP84 account descriptors, branches 0 and 1. */
class WatchDescriptor(text: String, val testnet: Boolean) {
    val text: String = text.trim()
    val origin: String
    val account: Int
    val branch: Int
    val xpub: String
    private val payload: ByteArray
    init {
        require(text.length <= 512)
        val parts = this.text.split('#')
        require(parts.size == 2 && parts[1] == checksum(parts[0])) { "Invalid descriptor checksum." }
        val m = Regex("wpkh\\(\\[([a-fA-F0-9]{8})/84['h]/([01])['h]/(0|[1-9][0-9]*)['h]\\]((?:xpub|tpub)[1-9A-HJ-NP-Za-km-z]+)/([01])/\\*\\)").matchEntire(parts[0])
        requireNotNull(m) { "Use a public BIP84 account descriptor." }
        origin = m.groupValues[1].lowercase(java.util.Locale.ROOT)
        require(m.groupValues[2] == if (testnet) "1" else "0") { "Wrong network." }
        account = requireNotNull(m.groupValues[3].toIntOrNull())
        branch = m.groupValues[5].toInt(); xpub = m.groupValues[4]
        payload = decodeBase58(xpub)
        val version = ByteBuffer.wrap(payload.copyOfRange(0, 4)).int
        require(payload.size == 78 && version == if (testnet) 0x043587cf else 0x0488b21e)
        require(payload[4].toInt() == 3 && ByteBuffer.wrap(payload.copyOfRange(9,13)).int.toLong().and(0xffffffffL) == account.toLong() + 0x80000000L)
        require(payload[45].toInt() in 2..3)
        CustomNamedCurves.getByName("secp256k1").curve.decodePoint(payload.copyOfRange(45,78))
    }
    fun address(index: Int): String {
        require(index >= 0)
        val curve = CustomNamedCurves.getByName("secp256k1")
        var pub = payload.copyOfRange(45,78); var chain = payload.copyOfRange(13,45)
        for (i in listOf(branch, index)) {
            val digest = Mac.getInstance("HmacSHA512").run { init(SecretKeySpec(chain, "HmacSHA512")); doFinal(pub + ByteBuffer.allocate(4).putInt(i).array()) }
            val scalar = BigInteger(1, digest.copyOfRange(0,32)); require(scalar < curve.n)
            val point = curve.curve.decodePoint(pub).add(curve.g.multiply(scalar)).normalize()
            require(!point.isInfinity); pub = point.getEncoded(true); chain = digest.copyOfRange(32,64)
        }
        val sha = MessageDigest.getInstance("SHA-256").digest(pub)
        val hash = ByteArray(20).also { RIPEMD160Digest().apply { update(sha,0,sha.size); doFinal(it,0) } }
        return WalletDerivation.publicWitnessAddress(hash, testnet)
    }
    companion object {
        private const val INPUT = "0123456789()[],'/*abcdefgh@:\$%{}IJKLMNOPQRSTUVWXYZ&+-.;<=>?!^_|~ijklmnopqrstuvwxyzABCDEFGH`#\"\\ "
        private const val OUTPUT = "qpzry9x8gf2tvdw0s3jn54khce6mua7l"
        fun checksum(body: String): String {
            var c = 1L; var cls = 0; var count = 0
            val generators = longArrayOf(0xf5dee51989L,0xa9fdca3312L,0x1bab10e32dL,0x3706b1677aL,0x644d626ffdL)
            fun step(v: Int) { val top = c ushr 35; c = ((c and 0x7ffffffffL) shl 5) xor v.toLong(); for (i in 0..4) if ((top ushr i) and 1L != 0L) c = c xor generators[i] }
            body.forEach { val pos = INPUT.indexOf(it); require(pos >= 0); step(pos and 31); cls = cls * 3 + (pos shr 5); count++; if (count == 3) { step(cls); cls = 0; count = 0 } }
            if (count > 0) step(cls)
            repeat(8) { step(0) }; c = c xor 1
            return (0..7).map { OUTPUT[((c ushr (5 * (7-it))) and 31).toInt()] }.joinToString("")
        }
        fun export(wallet: Bip32, network: BitcoinNetwork, account: Int): List<String> {
            val testnet = network == BitcoinNetwork.TESTNET
            val path = Bip32.accountPath(network, account)
            val xpub = wallet.derivation.extended(path, testnet = testnet)
            return listOf(0,1).map { branch ->
                val body = "wpkh([${wallet.fingerprint}/${path.removePrefix("m/")}]$xpub/$branch/*)"
                "$body#${checksum(body)}"
            }
        }
        fun pair(receive: String, change: String, testnet: Boolean): List<WatchDescriptor> {
            val a = WatchDescriptor(receive, testnet); val b = WatchDescriptor(change, testnet)
            require(a.branch == 0 && b.branch == 1 && a.origin == b.origin && a.account == b.account && a.xpub == b.xpub) { "Descriptors must belong to the same account." }
            return listOf(a,b)
        }
        private fun decodeBase58(text: String): ByteArray {
            val alphabet = "123456789ABCDEFGHJKLMNPQRSTUVWXYZabcdefghijkmnopqrstuvwxyz"
            var n = BigInteger.ZERO
            text.forEach { val digit = alphabet.indexOf(it); require(digit >= 0); n = n.multiply(BigInteger.valueOf(58)).add(BigInteger.valueOf(digit.toLong())) }
            val bytes = ByteArray(text.takeWhile { it == '1' }.length) + n.toByteArray().dropWhile { it == 0.toByte() }.toByteArray()
            require(bytes.size == 82)
            val raw = bytes.copyOfRange(0,78)
            val sha = MessageDigest.getInstance("SHA-256")
            require(sha.digest(sha.digest(raw)).copyOf(4).contentEquals(bytes.copyOfRange(78,82))) { "Invalid public key checksum." }
            return raw
        }
    }
}
