package com.dmrandevu.gallery.data

import android.util.Log
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.withContext
import kotlinx.serialization.json.Json
import okhttp3.HttpUrl.Companion.toHttpUrl
import okhttp3.MediaType.Companion.toMediaType
import okhttp3.OkHttpClient
import okhttp3.Request
import com.dmrandevu.gallery.media.censor.TimedWord
import okhttp3.RequestBody.Companion.asRequestBody
import okhttp3.RequestBody.Companion.toRequestBody
import okhttp3.Response
import org.json.JSONObject
import java.io.File
import java.net.URLEncoder
import java.util.concurrent.TimeUnit

/**
 * Every call the app makes against the DMRandevu server.
 *
 * Instagram ile giriş (sunucu: routes/galleryAppRoutes.js) bir anahtar veriyor; [ServiceLocator]'daki
 * ara katman onu sunucuya giden her isteğe `Authorization: Bearer` olarak ekliyor. Galeri yolları
 * (/admin/media-gallery-page, /admin/media-proxy, …) aynı anahtarla, yalnızca o Instagram hesabı için
 * açılıyor; abonelik yoksa 402 dönüyor ([SubscriptionRequiredException]).
 */
class GalleryRepository(
    private val client: OkHttpClient,
    private val settings: SettingsStore,
    private val session: SessionStore
) {

    // encodeDefaults: gönderilen bir pencere varsayılana eşit alanları (09:00, 21:00) da taşımalı.
    // Kapalıyken "Kaydet" yalnızca değişen alanları yolluyordu ve sunucu eksik saati geçersiz sayıyordu.
    private val json = Json { ignoreUnknownKeys = true; encodeDefaults = true }

    private val base: String get() = settings.baseUrl.trimEnd('/')

    /** URL that streams a CDN video through the server-side proxy (Range-capable). */
    fun proxyUrl(rawUrl: String): String =
        "$base/admin/media-proxy?url=" + URLEncoder.encode(rawUrl, "UTF-8")

    private val api: String get() = "$base/api/gallery/v1"

    // ── Instagram ile giriş ───────────────────────────────────────────────────────

    /** Giriş adresi: PKCE challenge'ına bağlı bir Instagram yetkilendirme sayfası. */
    suspend fun startSignIn(challenge: String): String = withContext(Dispatchers.IO) {
        val body = JSONObject().put("challenge", challenge).toString().toRequestBody(JSON_MEDIA_TYPE)
        client.newCall(Request.Builder().url("$api/auth/start").post(body).build()).execute().use { response ->
            if (response.code == 503) throw SignInClosedException()
            json.decodeFromString<SignInStart>(response.requireAccountBody()).url
        }
    }

    /** Tarayıcıdan dönen kod + doğrulayıcı → anahtar ve hesap. */
    suspend fun exchangeCode(code: String, verifier: String, deviceName: String): SignedIn = withContext(Dispatchers.IO) {
        val body = JSONObject().put("code", code).put("verifier", verifier).put("deviceName", deviceName)
            .toString().toRequestBody(JSON_MEDIA_TYPE)
        client.newCall(Request.Builder().url("$api/auth/token").post(body).build()).execute().use { response ->
            json.decodeFromString<SignedIn>(response.requireAccountBody())
        }
    }

    /** Yalnızca mağaza incelemesinin demo hesabı için: kullanıcı adı ve şifre. */
    suspend fun demoSignIn(username: String, password: String, deviceName: String): SignedIn = withContext(Dispatchers.IO) {
        val body = JSONObject().put("username", username).put("password", password).put("deviceName", deviceName)
            .toString().toRequestBody(JSON_MEDIA_TYPE)
        client.newCall(Request.Builder().url("$api/auth/password").post(body).build()).execute().use { response ->
            if (response.code == 401 || response.code == 404) throw BadLoginException()
            json.decodeFromString<SignedIn>(response.requireAccountBody())
        }
    }

    /** Hesap, kanallar ve abonelik. 401 → oturum bitti. */
    suspend fun me(): Me = withContext(Dispatchers.IO) {
        client.newCall(Request.Builder().url("$api/me").build()).execute().use { response ->
            json.decodeFromString<Me>(response.requireAccountBody())
        }
    }

    /** WhatsApp/Messenger bağlama sayfasına tek kullanımlık bağlantı (tarayıcıda açılacak). */
    suspend fun webSession(path: String): String = withContext(Dispatchers.IO) {
        val body = JSONObject().put("path", path).toString().toRequestBody(JSON_MEDIA_TYPE)
        client.newCall(Request.Builder().url("$api/web-session").post(body).build()).execute().use { response ->
            json.decodeFromString<WebSession>(response.requireAccountBody()).url
        }
    }

    /** Play'den gelen satın almayı sunucuya doğrulatır (sunucu Google'a soruyor ve onaylıyor). */
    suspend fun verifyGooglePurchase(purchaseToken: String): Subscription = withContext(Dispatchers.IO) {
        val body = JSONObject().put("purchaseToken", purchaseToken).toString().toRequestBody(JSON_MEDIA_TYPE)
        val slowClient = client.newBuilder().readTimeout(60, TimeUnit.SECONDS).build()
        slowClient.newCall(Request.Builder().url("$api/billing/google").post(body).build()).execute().use { response ->
            json.decodeFromString<SubscriptionResponse>(response.requireAccountBody()).subscription
        }
    }

    /** Çıkış: sunucudaki anahtarı iptal etmeyi DENER, her durumda yerelini siler. */
    suspend fun logout() = withContext(Dispatchers.IO) {
        try {
            client.newCall(
                Request.Builder().url("$api/auth/logout").post(ByteArray(0).toRequestBody(null)).build()
            ).execute().close()
        } catch (e: Exception) {
            Log.w("GalleryLogout", "server logout failed, clearing locally: ${e.message}")
        } finally {
            session.clearToken()
        }
    }

    private fun Response.requireAccountBody(): String {
        if (code == 401) throw UnauthorizedException()
        val text = body?.string().orEmpty()
        if (!isSuccessful) {
            val reason = runCatching { json.decodeFromString<CaptionError>(text) }.getOrNull()
            throw AccountRequestException(code, reason?.message ?: reason?.error)
        }
        return text
    }

    suspend fun loadPage(igId: String, offset: Int, limit: Int): GalleryPage = withContext(Dispatchers.IO) {
        val url = "$base/admin/media-gallery-page".toHttpUrl().newBuilder()
            .addQueryParameter("igId", igId)
            .addQueryParameter("offset", offset.toString())
            .addQueryParameter("limit", limit.toString())
            .build()
        client.newCall(Request.Builder().url(url).build()).execute().use { response ->
            json.decodeFromString<GalleryPage>(response.requireBody())
        }
    }

    /**
     * Deletes the whole conversation. A 404 means it is already gone — same end state.
     *
     * [seenUntil] is the conversation's `lastCustomerAt` as this phone loaded it. The server
     * refuses (409, [ConversationChangedException]) when the customer has written since.
     */
    suspend fun deleteConversation(
        salonId: String,
        clientId: String,
        seenUntil: Long?
    ) = withContext(Dispatchers.IO) {
        val url = "$base/admin/conversation/$salonId/$clientId".toHttpUrl().newBuilder()
            .apply { if (seenUntil != null) addQueryParameter("seenUntil", seenUntil.toString()) }
            .build()
        val request = Request.Builder()
            .url(url)
            .delete()
            .build()
        client.newCall(request).execute().use { response ->
            if (response.code == 401) throw UnauthorizedException()
            if (response.code == 409) throw ConversationChangedException()
            if (!response.isSuccessful && response.code != 404) {
                throw IllegalStateException("Delete failed: HTTP ${response.code}")
            }
        }
    }

    /**
     * OpenAI-backed caption; slow enough (10-30s) to need its own read timeout. [transcript] is the
     * video's own speech, already transcribed for subtitles (see `Captions`).
     */
    suspend fun generateCaption(
        salonId: String,
        clientId: String,
        rawMediaUrl: String,
        manualExplanation: String? = null,
        transcript: String? = null
    ): String = withContext(Dispatchers.IO) {
        val payload = JSONObject().apply {
            put("salonId", salonId)
            put("clientId", clientId)
            put("mediaUrl", rawMediaUrl)
            if (!manualExplanation.isNullOrBlank()) put("manualExplanation", manualExplanation)
            if (!transcript.isNullOrBlank()) put("transcript", transcript)
        }
        val request = Request.Builder()
            .url("$base/admin/generate-caption")
            .post(payload.toString().toRequestBody(JSON_MEDIA_TYPE))
            .build()
        val slowClient = client.newBuilder().readTimeout(90, TimeUnit.SECONDS).build()
        slowClient.newCall(request).execute().use { response ->
            if (response.code == 401) throw UnauthorizedException()
            val text = response.body?.string().orEmpty()
            if (!response.isSuccessful) {
                // Sunucu neden üretemediğini gövdede yazıyor, ama bu satır eskiden gövdeyi okumadan
                // "HTTP 404" diye atıyordu: sayfada yalnızca "Caption üretilemedi" kalıyor, logcat'te
                // hiçbir iz olmuyordu. Sebep ancak sunucu günlüğünden okunabiliyordu — yani telefonda
                // arıza aramanın hiçbir yolu yoktu. Gerekçe artık hem logcat'te hem ekranda.
                val reason = runCatching { json.decodeFromString<CaptionError>(text) }
                    .getOrNull()
                    ?.let { it.message ?: it.error }
                Log.w(CAPTION_TAG, "generate-caption HTTP ${'$'}{response.code}: ${'$'}{reason ?: text.take(200)}")
                throw CaptionFailedException(response.code, reason)
            }
            json.decodeFromString<CaptionResponse>(text).caption
        }
    }

    /**
     * [audio] (bir videonun ses izi, m4a) içindeki konuşma, zamanlı kelimeler olarak: altyazının
     * hammaddesi.
     *
     * NEDEN SUNUCUDA: telefonda çalışabilen whisper modelleri ya yanlış yazıyordu (small, gerçek bir
     * klipte "Suzuki Swift" yerine "suzu ki svift") ya da 30 saniyelik bir videoyu dakikalarca
     * işliyordu (medium) — oynatırken gösterilen bir altyazı için ikisi de olmaz. Sunucu sesi
     * OpenAI'a veriyor ve birkaç saniyede noktalamalı metni zamanlarıyla döndürüyor.
     *
     * Sunucunun söylediği gerekçe [TranscriptionFailedException]'da taşınıyor (bkz. [generateCaption]).
     */
    suspend fun transcribe(salonId: String, audio: File): List<TimedWord> = withContext(Dispatchers.IO) {
        val url = "$base/admin/transcribe".toHttpUrl().newBuilder()
            .addQueryParameter("salonId", salonId)
            .build()
        val request = Request.Builder()
            .url(url)
            .post(audio.asRequestBody(AUDIO_MEDIA_TYPE))
            .build()
        val slowClient = client.newBuilder()
            .writeTimeout(60, TimeUnit.SECONDS)
            .readTimeout(150, TimeUnit.SECONDS)
            .build()
        slowClient.newCall(request).execute().use { response ->
            if (response.code == 401) throw UnauthorizedException()
            val text = response.body?.string().orEmpty()
            if (!response.isSuccessful) {
                val reason = runCatching { json.decodeFromString<CaptionError>(text) }
                    .getOrNull()
                    ?.let { it.message ?: it.error }
                Log.w(TRANSCRIBE_TAG, "transcribe HTTP ${response.code}: ${reason ?: text.take(200)}")
                throw TranscriptionFailedException(response.code, reason)
            }
            json.decodeFromString<TranscriptResponse>(text).words.map {
                TimedWord(it.text, it.startMs * 1_000, it.endMs * 1_000)
            }
        }
    }

    // ── API ile paylaşım ("Planla"), sunucuda routes/galleryPublishRoutes.js ──────────────────

    /** Pencere, sıra ve paylaşımın şu an çalışıp çalışmadığı. */
    suspend fun publishState(igId: String): PublishState = withContext(Dispatchers.IO) {
        val url = "$base/admin/gallery-publish".toHttpUrl().newBuilder()
            .addQueryParameter("igId", igId)
            .build()
        client.newCall(Request.Builder().url(url).build()).execute().use { response ->
            json.decodeFromString<PublishState>(response.requirePublishBody())
        }
    }

    suspend fun savePublishWindow(igId: String, window: PublishWindow): PublishState = withContext(Dispatchers.IO) {
        val url = "$base/admin/gallery-publish/window".toHttpUrl().newBuilder()
            .addQueryParameter("igId", igId)
            .build()
        val body = json.encodeToString(PublishWindow.serializer(), window).toRequestBody(JSON_MEDIA_TYPE)
        client.newCall(Request.Builder().url(url).put(body).build()).execute().use { response ->
            json.decodeFromString<PublishState>(response.requirePublishBody())
        }
    }

    /**
     * Dışa aktarılmış videoyu sunucuya yükler, sonra açıklamasıyla sıraya ekler.
     *
     * NEDEN İKİ İSTEK: sunucuda çok parçalı gövde ayrıştırıcısı yok ve açıklama bir başlığa sığmıyor.
     * Video önce ham gövde olarak diske akıyor (altyazıdaki ses yüklemesiyle aynı yol), onu adıyla
     * anan JSON ikinci istekte geliyor. Sıraya eklenmeyen bir yükleme sunucuda altı saat sonra siliniyor.
     */
    suspend fun enqueueForPublish(
        igId: String,
        video: File,
        caption: String,
        salonId: String,
        clientId: String
    ): PublishEnqueued = withContext(Dispatchers.IO) {
        val uploadUrl = "$base/admin/gallery-publish/upload".toHttpUrl().newBuilder()
            .addQueryParameter("igId", igId)
            .build()
        val slowClient = client.newBuilder()
            .writeTimeout(5, TimeUnit.MINUTES)
            .readTimeout(2, TimeUnit.MINUTES)
            .build()
        val upload = slowClient.newCall(
            Request.Builder().url(uploadUrl).post(video.asRequestBody(VIDEO_MEDIA_TYPE)).build()
        ).execute().use { response ->
            json.decodeFromString<PublishUpload>(response.requirePublishBody())
        }
        val payload = JSONObject().apply {
            put("igId", igId)
            put("uploadId", upload.uploadId)
            put("caption", caption)
            put("salonId", salonId)
            put("clientId", clientId)
        }
        client.newCall(
            Request.Builder()
                .url("$base/admin/gallery-publish/queue")
                .post(payload.toString().toRequestBody(JSON_MEDIA_TYPE))
                .build()
        ).execute().use { response ->
            json.decodeFromString<PublishEnqueued>(response.requirePublishBody())
        }
    }

    /** Henüz paylaşılmaya başlamamış bir videoyu sıradan çıkarır (biteni listeden siler). */
    suspend fun removeFromPublishQueue(igId: String, itemId: String): PublishState = withContext(Dispatchers.IO) {
        val url = "$base/admin/gallery-publish/queue/$itemId".toHttpUrl().newBuilder()
            .addQueryParameter("igId", igId)
            .build()
        client.newCall(Request.Builder().url(url).delete().build()).execute().use { response ->
            json.decodeFromString<PublishState>(response.requirePublishBody())
        }
    }

    /** Sıradaki bir videonun açıklamasını değiştirir. Paylaşım başlamışsa sunucu 409 ile reddediyor. */
    suspend fun updatePublishCaption(igId: String, itemId: String, caption: String): PublishState =
        withContext(Dispatchers.IO) {
            val url = "$base/admin/gallery-publish/queue/$itemId".toHttpUrl().newBuilder()
                .addQueryParameter("igId", igId)
                .build()
            val body = org.json.JSONObject().put("caption", caption).toString().toRequestBody(JSON_MEDIA_TYPE)
            client.newCall(Request.Builder().url(url).patch(body).build()).execute().use { response ->
                json.decodeFromString<PublishState>(response.requirePublishBody())
            }
        }

    /**
     * Paylaşım yollarının cevabı. 403 `not_enabled` ve 404 (bu yolu bilmeyen eski sunucu) aynı
     * şey: bu hesapta düğme olmamalı. Gerisi sunucunun Türkçe cümlesiyle [PublishFailedException].
     */
    private fun Response.requirePublishBody(): String {
        if (code == 401) throw UnauthorizedException()
        val text = body?.string().orEmpty()
        if (isSuccessful) return text
        val reason = runCatching { json.decodeFromString<CaptionError>(text) }.getOrNull()
        if (code == 404 && reason?.message == null) throw PublishDisabledException()
        if (code == 403 && reason?.error == "not_enabled") throw PublishDisabledException()
        Log.w(PUBLISH_TAG, "gallery-publish HTTP $code: ${reason?.message ?: text.take(200)}")
        throw PublishFailedException(code, reason?.message ?: reason?.error)
    }

    /** Body text of a successful response; maps the server's 401 JSON onto a typed failure. */
    private fun Response.requireBody(): String {
        if (code == 401) throw UnauthorizedException()
        if (code == 402) throw SubscriptionRequiredException()
        val text = body?.string().orEmpty()
        if (!isSuccessful) throw IllegalStateException("HTTP $code")
        return text
    }

    private companion object {
        const val CAPTION_TAG = "GalleryCaption"
        const val TRANSCRIBE_TAG = "GalleryTranscribe"
        const val PUBLISH_TAG = "GalleryPublish"

        val JSON_MEDIA_TYPE = "application/json; charset=utf-8".toMediaType()
        val AUDIO_MEDIA_TYPE = "audio/mp4".toMediaType()
        val VIDEO_MEDIA_TYPE = "video/mp4".toMediaType()
    }
}

/** Silinmedi: müşteri, bu telefon onu yükledikten sonra yeniden yazdı (sunucunun 409'u). */
class ConversationChangedException : Exception("The customer wrote again; not deleted")

/**
 * Caption üretilemedi ve sunucu bunun nedenini söyledi. [serverMessage] doğrudan kullanıcıya
 * gösteriliyor: "konuşma bulunamadı" ile "yapay zekâ yanıt vermedi" arasındaki fark, aynı ekranda
 * bekleyen kişi için bir sonraki adımı belirliyor.
 */
class CaptionFailedException(
    val status: Int,
    val serverMessage: String?
) : Exception("Caption failed: HTTP ${'$'}status ${'$'}{serverMessage.orEmpty()}")

/**
 * Konuşma yazıya dökülemedi. [serverMessage] sunucunun Türkçe gerekçesi ("Konuşma yazıya
 * dökülemedi — biraz sonra tekrar deneyin."), ekranda gösterilebilir.
 */
class TranscriptionFailedException(
    val status: Int,
    val serverMessage: String?
) : Exception("Transcription failed: HTTP $status ${serverMessage.orEmpty()}")
