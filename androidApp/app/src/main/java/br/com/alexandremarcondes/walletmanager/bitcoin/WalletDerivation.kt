package br.com.alexandremarcondes.walletmanager.bitcoin

import br.com.alexandremarcondes.walletmanager.Util.base58CheckEncode
import br.com.alexandremarcondes.walletmanager.wordlists.*
import java.math.BigInteger
import java.nio.ByteBuffer
import java.security.MessageDigest
import java.text.Normalizer
import javax.crypto.Mac
import javax.crypto.spec.SecretKeySpec
import org.bouncycastle.crypto.digests.RIPEMD160Digest
import org.bouncycastle.crypto.ec.CustomNamedCurves

/** Offline Bitcoin derivation. Seed bytes are explicit; no implicit BIP39 conversion. */
class WalletDerivation(seed: ByteArray) {
    private val curve = CustomNamedCurves.getByName("secp256k1")
    private val master: Node
    init {
        require(seed.size in 16..64) { "Seed must contain 16–64 bytes." }
        val digest = hmac("Bitcoin seed".toByteArray(), seed)
        master = Node(BigInteger(1, digest.copyOfRange(0, 32)), digest.copyOfRange(32, 64))
        require(master.key.signum() > 0 && master.key < curve.n) { "Invalid master key." }
    }
    private inner class Node(val key: BigInteger, val chain: ByteArray, val depth: Int = 0,
                             val fingerprint: ByteArray = ByteArray(4), val index: Long = 0) {
        fun publicKey(): ByteArray = curve.g.multiply(key).normalize().getEncoded(true)
        fun child(index: Long): Node {
            require(index in 0..0xffffffffL && depth < 255) { "Invalid child index or depth." }
            val input = (if (index >= 0x80000000L) byteArrayOf(0) + scalar(key) else publicKey()) + ser(index)
            val digest = hmac(chain, input)
            val left = BigInteger(1, digest.copyOfRange(0, 32))
            val next = (left + key).mod(curve.n)
            require(left < curve.n && next.signum() != 0) { "Invalid BIP32 child; choose the next index." }
            return Node(next, digest.copyOfRange(32, 64), depth + 1, hash160(publicKey()).copyOf(4), index)
        }
        fun extended(privateKey: Boolean, testnet: Boolean, purpose: Int): String {
            val version = when (purpose) {
                49 -> if (testnet) (if (privateKey) 0x044a4e28 else 0x044a5262) else (if (privateKey) 0x049d7878 else 0x049d7cb2)
                84 -> if (testnet) (if (privateKey) 0x045f18bc else 0x045f1cf6) else (if (privateKey) 0x04b2430c else 0x04b24746)
                else -> if (testnet) (if (privateKey) 0x04358394 else 0x043587cf) else (if (privateKey) 0x0488ade4 else 0x0488b21e)
            }
            return (ser(version.toLong()) + byteArrayOf(depth.toByte()) + fingerprint + ser(index) + chain +
                if (privateKey) byteArrayOf(0) + scalar(key) else publicKey()).base58CheckEncode()
        }
    }
    fun extended(path: String, privateKey: Boolean = false, testnet: Boolean = false) = node(path).extended(privateKey, testnet, 32)
    fun rootPublicKey(testnet: Boolean) = master.extended(false, testnet, 32)
    fun rootPrivateKey(testnet: Boolean) = master.extended(true, testnet, 32)
    val fingerprint: String get() = hash160(master.publicKey()).copyOf(4).hex()
    val walletId: String get() = MessageDigest.getInstance("SHA-256").digest(master.publicKey() + master.chain).hex()
    private fun node(path: String): Node {
        require(Regex("m(/(0|[1-9][0-9]*)'?){0,10}").matches(path)) { "Use a path such as m/84'/0'/0'/0/0 (up to 10 levels)." }
        return path.split('/').drop(1).fold(master) { node, part ->
            val index = part.removeSuffix("'").toLongOrNull()
            require(index != null && index in 0..0x7fffffffL) { "Path index must be between 0 and 2147483647." }
            node.child(index + if (part.endsWith("'")) 0x80000000L else 0)
        }
    }
    data class Key(val path: String, val publicHex: String, val wif: String, val legacy: String,
                   val native: String, val nested: String, val script: String, val nestedScript: String, val scriptSig: String)
    data class Account(val path: String, val privateKey: String, val publicKey: String, val addresses: List<Key>)
    data class Child(val path: String, val mnemonic: String)
    fun derive(path: String, testnet: Boolean = false): Key {
        val node = node(path)
        val hash = hash160(node.publicKey())
        val witness = byteArrayOf(0, 20) + hash
        val scriptHash = hash160(witness)
        return Key(path, node.publicKey().hex(), (byteArrayOf(if (testnet) 0xef.toByte() else 0x80.toByte()) + scalar(node.key) + byteArrayOf(1)).base58CheckEncode(),
            (byteArrayOf(if (testnet) 111 else 0) + hash).base58CheckEncode(), bech32(hash, testnet),
            (byteArrayOf(if (testnet) 196.toByte() else 5) + scriptHash).base58CheckEncode(), witness.hex(),
            (byteArrayOf(0xa9.toByte(), 20) + scriptHash + byteArrayOf(0x87.toByte())).hex(), (byteArrayOf(22) + witness).hex())
    }
    fun account(purpose: Int, testnet: Boolean = false, account: Long = 0, change: Int = 0, start: Long = 0, count: Int = 5): Account {
        require(purpose in listOf(44,49,84)) { "Choose BIP44, BIP49 or BIP84." }
        require(account in 0..0x7fffffffL && change in 0..1 && start in 0..0x7fffffffL && count in 1..100 && start + count - 1 <= 0x7fffffffL) { "Use valid indices, change 0 or 1, and 1–100 addresses." }
        val path = "m/$purpose'/${if (testnet) 1 else 0}'/$account'"
        val node = node(path)
        return Account(path, node.extended(true,testnet,purpose), node.extended(false,testnet,purpose),
            (0 until count).map { derive("$path/$change/${start + it}", testnet) })
    }
    fun child(language: String = "English", count: Int = 12, index: Long = 0): Child {
        require(count in listOf(12,15,18,21,24) && index in 0..0x7fffffffL) { "BIP85 supports 12, 15, 18, 21 or 24 words and index 0–2147483647." }
        val (code, dictionary) = when(language) {
            "English" -> 0 to englishWordlist
            "Español" -> 3 to spanishWordlist
            "Português" -> 9 to portugueseWordlist
            else -> throw IllegalArgumentException("Unsupported language.")
        }
        val path = "m/83696968'/39'/$code'/$count'/$index'"
        val entropy = hmac("bip-entropy-from-k".toByteArray(), scalar(node(path).key)).copyOf(count / 3 * 4)
        val bits = entropy.joinToString("") { (it.toInt() and 255).toString(2).padStart(8,'0') } +
            MessageDigest.getInstance("SHA-256").digest(entropy).joinToString("") { (it.toInt() and 255).toString(2).padStart(8,'0') }.take(count / 3)
        return Child(path, bits.chunked(11).joinToString(" ") { dictionary[it.toInt(2)] }).also { entropy.fill(0) }
    }
    companion object {
        fun bip39Seed(words: List<String>, passphrase: String = ""): ByteArray {
            val password = Normalizer.normalize(words.joinToString(" "), Normalizer.Form.NFKD).toByteArray(Charsets.UTF_8)
            val salt = Normalizer.normalize("mnemonic$passphrase", Normalizer.Form.NFKD).toByteArray(Charsets.UTF_8) + byteArrayOf(0,0,0,1)
            var u = hmac(password, salt)
            val result = u.copyOf()
            repeat(2047) { u = hmac(password,u); for (i in result.indices) result[i] = (result[i].toInt() xor u[i].toInt()).toByte() }
            password.fill(0); u.fill(0)
            return result
        }
        private fun hmac(key: ByteArray, data: ByteArray): ByteArray = Mac.getInstance("HmacSHA512").run { init(SecretKeySpec(key,"HmacSHA512")); doFinal(data) }
        private fun scalar(key: BigInteger) = key.toByteArray().takeLast(32).toByteArray().let { ByteArray(32 - it.size) + it }
        private fun ser(value: Long) = ByteBuffer.allocate(4).putInt(value.toInt()).array()
        private fun hash160(data: ByteArray): ByteArray {
            val hash = MessageDigest.getInstance("SHA-256").digest(data)
            return ByteArray(20).also { out -> RIPEMD160Digest().apply { update(hash,0,hash.size); doFinal(out,0) } }
        }
        private fun ByteArray.hex() = joinToString("") { "%02x".format(it.toInt() and 255) }
        internal fun publicWitnessAddress(hash: ByteArray, testnet: Boolean): String = bech32(hash, testnet)
        private fun bech32(hash: ByteArray, testnet: Boolean): String {
            val hrp = if (testnet) "tb" else "bc"
            val data = mutableListOf(0)
            var acc = 0; var bits = 0
            for (byte in hash) { acc = ((acc shl 8) or (byte.toInt() and 255)) and 0xffff; bits += 8
                while (bits >= 5) { bits -= 5; data += (acc shr bits) and 31 } }
            if (bits > 0) data += (acc shl (5-bits)) and 31
            var chk = 1
            val generators = intArrayOf(0x3b6a57b2,0x26508e6d,0x1ea119fa,0x3d4233dd,0x2a1462b3)
            for (value in hrp.map { it.code shr 5 } + listOf(0) + hrp.map { it.code and 31 } + data + List(6){0}) {
                val top = chk ushr 25; chk = ((chk and 0x1ffffff) shl 5) xor value
                for (i in 0..4) if (((top shr i) and 1) != 0) chk = chk xor generators[i]
            }
            chk = chk xor 1
            val alphabet = "qpzry9x8gf2tvdw0s3jn54khce6mua7l"
            return hrp + "1" + (data + (0..5).map { (chk shr (5 * (5-it))) and 31 }).map { alphabet[it] }.joinToString("")
        }
    }
}
