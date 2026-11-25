package com.dmrandevu.gallery.data

import android.util.Log
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.withContext
import kotlinx.serialization.json.Json
import okhttp3.FormBody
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
 * Every call the app makes against the DMRandevu admin API. All endpoints are gated by the
 * express-session cookie, which [PersistentCookieJar] carries automatically.
 */
class GalleryRepository(
    private val client: OkHttpClient,
    private val settings: SettingsStore,
    private val cookieJar: PersistentCookieJar
) {

    // encodeDefaults: gönderilen bir pencere varsayılana eşit alanları (21:00, 60 dk) da taşımalı.
    // Kapalıyken "Kaydet" yalnızca değişen alanları yolluyordu ve sunucu eksik saati geçersiz sayıyordu.
    private val json = Json { ignoreUnknownKeys = true; encodeDefaults = true }

    private val base: String get() = settings.baseUrl.trimEnd('/')

    /** URL that streams a CDN video through the server-side proxy (Range-capable). */
    fun proxyUrl(rawUrl: String): String =
        "$base/admin/media-proxy?url=" + URLEncoder.encode(rawUrl, "UTF-8")

    /**
     * The login route answers with a 302 either way, so success is decided by the Location
     * header — redirects must stay off or we would follow it and lose that signal.
     */
    suspend fun login(baseUrl: String, username: String, password: String): Boolean =
        withContext(Dispatchers.IO) {
            settings.baseUrl = baseUrl
            val body = FormBody.Builder()
                .add("username", username)
                .add("password", password)
                .build()
            val request = Request.Builder()
                .url("${baseUrl.trimEnd('/')}/admin/auth/login")
                .post(body)
                .build()
            val noRedirect = client.newBuilder()
                .followRedirects(false)
                .followSslRedirects(false)
                .build()
            noRedirect.newCall(request).execute().use { response ->
                // The Set-Cookie on this very 302 is what the cookie jar stores.
                val location = response.header("Location").orEmpty()
                response.isRedirect && !location.contains("/admin/login")
            }
        }

    /**
     * Account identifier → Instagram id.
     *
     * A numeric entry is already an id and is used as-is — the same passthrough the server does.
     * That also means the app can talk to a server that does not carry the resolve endpoint yet,
     * as long as the id is typed instead of the @handle.
     */
    suspend fun resolveAccount(igUsername: String): ResolveResponse {
        val account = igUsername.trim().removePrefix("@")
        if (account.isNotEmpty() && account.all { it.isDigit() }) {
            return ResolveResponse(igId = account, username = account)
        }
        return withContext(Dispatchers.IO) {
            val url = "$base/admin/media-gallery-resolve".toHttpUrl().newBuilder()
                .addQueryParameter("username", account)
                .build()
            client.newCall(Request.Builder().url(url).build()).execute().use { response ->
                if (response.code == 404) {
                    // Either the account is unknown, or this server predates the resolve
                    // endpoint. Fall back to the handles we already know the id for, so the
                    // app keeps working against a server that has not been updated yet.
                    KNOWN_ACCOUNTS[account.lowercase()]
                        ?.let { return@use ResolveResponse(igId = it, username = account) }
                    throw AccountNotFoundException()
                }
                json.decodeFromString<ResolveResponse>(response.requireBody())
            }
        }
    }

    /** Cheapest authenticated call that proves the stored session cookie is still good. */
    suspend fun isSessionValid(igId: String): Boolean = try {
        loadPage(igId, offset = 0, limit = 1)
        true
    } catch (e: UnauthorizedException) {
        false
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

    /** OpenAI-backed caption; slow enough (10-30s) to need its own read timeout. */
    suspend fun generateCaption(
        salonId: String,
        clientId: String,
        rawMediaUrl: String,
        manualExplanation: String? = null
    ): String = withContext(Dispatchers.IO) {
        val payload = JSONObject().apply {
            put("salonId", salonId)
            put("clientId", clientId)
            put("mediaUrl", rawMediaUrl)
            if (!manualExplanation.isNullOrBlank()) put("manualExplanation", manualExplanation)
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

    /**
     * Kişinin KENDİ şifresini değiştirir. Hangi şifrenin değiştiği oturumdan belli; istekte kullanıcı
     * adı yok. Sunucu "mevcut şifre yanlış"ı 400 ile söylüyor, 401 ile değil: 401 "oturumun bitti"
     * demek ve kişiyi giriş ekranına atardı.
     */
    suspend fun changePassword(currentPassword: String, newPassword: String) = withContext(Dispatchers.IO) {
        val payload = JSONObject().apply {
            put("currentPassword", currentPassword)
            put("newPassword", newPassword)
        }
        val request = Request.Builder()
            .url("$base/admin/account/password")
            .post(payload.toString().toRequestBody(JSON_MEDIA_TYPE))
            .build()
        client.newCall(request).execute().use { response ->
            if (response.code == 401) throw UnauthorizedException()
            val text = response.body?.string().orEmpty()
            if (!response.isSuccessful) {
                val reason = when (response.code) {
                    // Giriş denemeleriyle aynı hatalı-deneme bütçesi; sunucu düz metinle yanıtlıyor.
                    429 -> "Çok fazla hatalı deneme. 15 dakika sonra tekrar deneyin."
                    else -> runCatching { json.decodeFromString<CaptionError>(text) }.getOrNull()?.error
                }
                throw PasswordChangeException(reason ?: "Şifre değiştirilemedi (HTTP ${response.code}).")
            }
        }
    }

    /**
     * Çıkış: sunucudaki oturumu kapatmayı DENER, her durumda yerel çerezi siler.
     *
     * Sunucuya ulaşılamasa bile çıkış yapılmış olmalı — çıkış, ağın varlığına bağlı bir şey
     * olmamalı. Sunucu oturumu en geç yedi gün sonra kendiliğinden bitiyor.
     */
    suspend fun logout() = withContext(Dispatchers.IO) {
        try {
            val noRedirect = client.newBuilder().followRedirects(false).followSslRedirects(false).build()
            noRedirect.newCall(Request.Builder().url("$base/admin/logout").build()).execute().close()
        } catch (e: Exception) {
            Log.w("GalleryLogout", "server logout failed, clearing locally: ${e.message}")
        } finally {
            clearSession()
        }
    }

    fun clearSession() = cookieJar.clear()

    /** Body text of a successful response; maps the server's 401 JSON onto a typed failure. */
    private fun Response.requireBody(): String {
        if (code == 401) throw UnauthorizedException()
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

        /** Handle → Instagram id, for servers without /admin/media-gallery-resolve. */
        val KNOWN_ACCOUNTS = mapOf(
            "trafik_cezasi" to "17841468848724091",
            "trafykamerasi" to "17841472755272054"
        )
    }
}

class AccountNotFoundException : Exception("Account not found")

/** Silinmedi: müşteri, bu telefon onu yükledikten sonra yeniden yazdı (sunucunun 409'u). */
class ConversationChangedException : Exception("The customer wrote again; not deleted")

/** Şifre değişmedi; [message] sunucunun söylediği (Türkçe) sebep, doğrudan ekrana yazılabilir. */
class PasswordChangeException(message: String) : Exception(message)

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
