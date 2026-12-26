package app.kode.crypto

import org.bouncycastle.crypto.agreement.X25519Agreement
import org.bouncycastle.crypto.params.Ed25519PrivateKeyParameters
import org.bouncycastle.crypto.params.X25519PrivateKeyParameters
import org.bouncycastle.crypto.params.X25519PublicKeyParameters

data class IdentityPublic(
    val agreement: ByteArray,
    val signing: ByteArray,
) {
    fun fingerprintMaterial(): ByteArray = Bytes.concat(agreement, signing)

    override fun equals(other: Any?): Boolean {
        if (other !is IdentityPublic) return false
        return agreement.contentEquals(other.agreement) && signing.contentEquals(other.signing)
    }

    override fun hashCode(): Int = agreement.contentHashCode() * 31 + signing.contentHashCode()
}

data class LocalIdentity(
    val agreementPrivate: ByteArray,
    val signingPrivate: ByteArray,
    val publicIdentity: IdentityPublic,
    val kodeID: String,
) {
    companion object {
        fun generate(): LocalIdentity = fromPrivate(Bytes.random(32), Bytes.random(32))

        fun fromPrivate(agreementPrivate: ByteArray, signingPrivate: ByteArray): LocalIdentity {
            val agreementPub = X25519PrivateKeyParameters(agreementPrivate, 0).generatePublicKey().encoded
            val signingPub = Ed25519PrivateKeyParameters(signingPrivate, 0).generatePublicKey().encoded
            val publicIdentity = IdentityPublic(agreementPub, signingPub)
            return LocalIdentity(agreementPrivate, signingPrivate, publicIdentity, deriveKodeID(publicIdentity))
        }
    }
}

fun deriveKodeID(identity: IdentityPublic): String {
    val hex = Bytes.hex(Bytes.sha256(identity.fingerprintMaterial())).uppercase()
    return "KODE-${hex.take(4)}-${hex.drop(4).take(4)}"
}

fun inboxToken(agreementPublic: ByteArray): ByteArray =
    Bytes.sha256(Bytes.concat("kode-inbox-v2:".toByteArray(), agreementPublic))

fun inboxTokenHex(agreementPublic: ByteArray): String = Bytes.hex(inboxToken(agreementPublic))

fun sharedSecret(myAgreementPrivate: ByteArray, theirAgreementPublic: ByteArray): ByteArray {
    val agreement = X25519Agreement()
    agreement.init(X25519PrivateKeyParameters(myAgreementPrivate, 0))
    val secret = ByteArray(32)
    agreement.calculateAgreement(X25519PublicKeyParameters(theirAgreementPublic, 0), secret, 0)
    return secret
}

fun isInitiator(localID: String, remoteID: String): Boolean = localID < remoteID

fun pairwiseRoot(shared: ByteArray, initiatorID: String, responderID: String): ByteArray {
    val ordered = listOf(initiatorID, responderID).sorted().joinToString("|")
    return Bytes.hkdfSha256(
        ikm = shared,
        salt = "kode-root-salt-v1".toByteArray(),
        info = "kode-pairwise-root|$ordered".toByteArray(),
        length = 32,
    )
}

fun callAudioKey(shared: ByteArray): ByteArray =
    Bytes.sha256(Bytes.concat(shared, "kode-call-audio".toByteArray()))
