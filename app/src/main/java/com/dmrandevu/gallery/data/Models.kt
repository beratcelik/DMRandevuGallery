package com.dmrandevu.gallery.data

import kotlinx.serialization.SerialName
import kotlinx.serialization.Serializable

/** The inbox a conversation came in through. One account's gallery mixes all three. */
enum class ChatChannel { INSTAGRAM, FACEBOOK, WHATSAPP }

/** One customer conversation carrying at least one video, as returned by /admin/media-gallery-page. */
@Serializable
data class Conversation(
    val salonId: String,
    val clientId: String,
    /**
     * An Instagram @handle without the @ — or, on Messenger and WhatsApp, a person's name or a
     * phone number. Show [displayName], which knows the difference.
     */
    val clientName: String = "",
    /**
     * "instagram", "facebook" or "whatsapp". Servers from before WhatsApp and Messenger reached the
     * gallery do not send it; [channel] then reads the clientId prefix, which those servers used too.
     */
    @SerialName("channel") val channelName: String? = null,
    /** Opaque: always played through the server's media proxy, never fetched directly. */
    val urls: List<String> = emptyList(),
    /** Index-aligned with [urls]: when each video arrived. */
    val mediaTs: List<String?> = emptyList(),
    val lastMessageDate: String? = null,
    /**
     * Müşterinin son mesajının anı (ms), sayfa yüklendiği hâliyle.
     *
     * Silerken `seenUntil` olarak geri gidiyor: "bu müşteriyi buraya kadar gördüm". Müşteri o
     * andan sonra yazdıysa sunucu silmiyor (409) — telefondaki liste saatlerce eski olabiliyor
     * ve onun üstünden ilerlemek, kimsenin görmediği yeni videoları da silerdi. Eski sunucu
     * göndermiyor; o zaman silme eskisi gibi koşulsuz.
     */
    val lastCustomerAt: Long? = null
) {
    /** Stable identity — the delete flow tracks pages by this, never by list index. */
    val key: String get() = "$salonId:$clientId"

    val channel: ChatChannel
        get() = when (channelName) {
            "instagram" -> ChatChannel.INSTAGRAM
            "facebook" -> ChatChannel.FACEBOOK
            "whatsapp" -> ChatChannel.WHATSAPP
            else -> when {
                clientId.startsWith("fb:") -> ChatChannel.FACEBOOK
                clientId.startsWith("wa:") -> ChatChannel.WHATSAPP
                else -> ChatChannel.INSTAGRAM
            }
        }

    /** The customer as the header shows them. Only Instagram has @handles. */
    val displayName: String
        get() = if (channel == ChatChannel.INSTAGRAM) "@$clientName" else clientName

    /** Send time of one video, falling back to the conversation's own last-message date. */
    fun sentAt(index: Int): String? = mediaTs.getOrNull(index) ?: lastMessageDate
}

@Serializable
data class GalleryPage(
    val items: List<Conversation> = emptyList(),
    val nextOffset: Int = 0,
    val hasMore: Boolean = false,
    /** Video-carrying conversations this account has in total, not just on this page. */
    val total: Int = 0,
    /** Instagram planı: bu ayın video hakkı; dolduysa yeni videolar sayfaya konmuyor. */
    val quota: Quota? = null
)

@Serializable
data class ResolveResponse(
    val igId: String,
    val username: String = ""
)

@Serializable
data class CaptionResponse(
    val caption: String = ""
)

/**
 * Caption ucunun hata gövdesi: `{ error, message }`. Sunucu neden üretemediğini ("Conversation
 * not found", "No conversation messages found", LLM hatası) burada söylüyor; bu model olmadan o
 * cümle istemcide okunmadan atılıyordu.
 */
@Serializable
data class CaptionError(
    val error: String? = null,
    val message: String? = null
)

/** `/admin/transcribe`'ın cevabı: konuşma, zamanlı kelimeler olarak (altyazı için). */
@Serializable
data class TranscriptResponse(
    val words: List<TranscriptWord> = emptyList()
)

@Serializable
data class TranscriptWord(
    val text: String,
    val startMs: Long,
    val endMs: Long
)

/** Thrown when the server rejects the session; the UI drops back to the login screen. */
class UnauthorizedException : Exception("Not authenticated")
