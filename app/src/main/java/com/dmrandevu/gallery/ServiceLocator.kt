package com.dmrandevu.gallery

import android.content.Context
import android.content.pm.ApplicationInfo
import android.os.Build
import androidx.media3.common.util.UnstableApi
import com.dmrandevu.gallery.billing.PlayBilling
import com.dmrandevu.gallery.data.AccountSession
import com.dmrandevu.gallery.data.GalleryRepository
import com.dmrandevu.gallery.data.IhbarRepository
import com.dmrandevu.gallery.data.SessionStore
import com.dmrandevu.gallery.data.SettingsStore
import com.dmrandevu.gallery.media.Downloader
import com.dmrandevu.gallery.media.VideoExporter
import com.dmrandevu.gallery.media.censor.AudioCensor
import com.dmrandevu.gallery.media.censor.CensorModels
import com.dmrandevu.gallery.media.censor.ManualMarks
import com.dmrandevu.gallery.media.speech.Transcriber
import com.dmrandevu.gallery.media.speech.Captions
import com.dmrandevu.gallery.media.speech.Transcripts
import okhttp3.HttpUrl
import okhttp3.HttpUrl.Companion.toHttpUrlOrNull
import okhttp3.OkHttpClient
import java.util.concurrent.TimeUnit

/**
 * Hand-rolled singletons. One user, one screen pair, a handful of dependencies — a DI framework
 * would cost more than it saves here.
 */
@UnstableApi
object ServiceLocator {

    lateinit var appContext: Context
        private set

    lateinit var settings: SettingsStore
        private set

    /** Instagram girişinin anahtarı ve bekleyen PKCE doğrulayıcısı. */
    lateinit var session: SessionStore
        private set

    /** Giriş, abonelik ve çıkış; MainActivity hangi ekranı çizeceğini buradan okuyor. */
    lateinit var account: AccountSession
        private set

    /** Hata ayıklama yapısı: yalnızca bunda sunucu adresi elle değiştirilebiliyor. */
    var debuggable: Boolean = false
        private set

    lateinit var client: OkHttpClient
        private set

    lateinit var repository: GalleryRepository
        private set

    /**
     * Trafik İhbar köprüsü. DMRandevu üzerinden gidiyor (giriş yapan kişinin oturumuyla); İhbar'ın
     * belirteci sunucuda tutuluyor (bkz. IhbarRepository).
     */
    lateinit var ihbarRepository: IhbarRepository
        private set

    lateinit var censorModels: CensorModels
        private set

    /** Videoların konuşması (altyazı, küfür filtresi); oynatma ve dışa aktarma aynı önbelleği kullanıyor. */
    lateinit var transcripts: Transcripts
        private set

    /** Videoların caption'ı, konuşmasıyla birlikte; oynatmanın 5. saniyesinde arkada yazılıyor. */
    lateinit var captions: Captions
        private set

    /** Stretches the operator marked by hand, for clips the recognizer cannot place. */
    lateinit var manualMarks: ManualMarks
        private set

    lateinit var exporter: VideoExporter
        private set

    lateinit var downloader: Downloader
        private set

    fun init(context: Context) {
        if (::repository.isInitialized) return
        appContext = context.applicationContext
        val prefs = appContext.getSharedPreferences("dmrandevu_gallery", Context.MODE_PRIVATE)
        debuggable = (appContext.applicationInfo.flags and ApplicationInfo.FLAG_DEBUGGABLE) != 0
        settings = SettingsStore(prefs, allowServerOverride = debuggable)
        settings.forgetPasswordLogin()
        session = SessionStore(prefs)
        client = OkHttpClient.Builder()
            .connectTimeout(15, TimeUnit.SECONDS)
            .readTimeout(30, TimeUnit.SECONDS)
            .addInterceptor { chain ->
                val request = chain.request()
                // The server rejects bot-shaped User-Agents (curl/python/java/...), so we
                // announce ourselves explicitly instead of relying on OkHttp's default.
                val builder = request.newBuilder().header("User-Agent", USER_AGENT)
                // ANAHTAR YALNIZCA BİZİM SUNUCUYA: aynı istemci CDN'den video da indiriyor; anahtar
                // oraya gitmemeli.
                val token = session.token
                val ours = token != null && isOurServer(request.url)
                if (ours) builder.header("Authorization", "Bearer $token")
                val response = chain.proceed(builder.build())
                if (ours) {
                    when (response.code) {
                        401 -> account.onUnauthorized(token!!)
                        402 -> account.onSubscriptionRequired()
                    }
                }
                response
            }
            .build()
        repository = GalleryRepository(client, settings, session)
        account = AccountSession(
            repository,
            session,
            settings,
            PlayBilling(appContext),
            deviceName = listOf(Build.MANUFACTURER, Build.MODEL).joinToString(" ").trim()
        )
        ihbarRepository = IhbarRepository(client, settings)
        censorModels = CensorModels(appContext, client)
        manualMarks = ManualMarks(prefs)
        transcripts = Transcripts(appContext, repository, client)
        captions = Captions(repository, transcripts)
        exporter = VideoExporter(
            appContext,
            AudioCensor(appContext, censorModels),
            // Oynatırken alınmışsa önbellekten, yoksa dışa aktarılan videonun kendi sesinden.
            Transcriber { input, source -> transcripts.words(source.mediaUrl, source.salonId, input) }
        )
        downloader = Downloader(appContext, client, repository, exporter)
    }

    /** Bu adres cheto.ai'ye mi (ya da hata ayıklamada elle verilen sunucuya mı) gidiyor. */
    private fun isOurServer(url: HttpUrl): Boolean {
        val server = settings.baseUrl.toHttpUrlOrNull() ?: return false
        return url.host.equals(server.host, ignoreCase = true) && url.port == server.port
    }

    /** Anahtar, bu telefonun sunucuya giden isteklerine (ör. MediaMetadataRetriever) eklenecek başlık. */
    fun authHeaders(): Map<String, String> = buildMap {
        put("User-Agent", USER_AGENT)
        session.token?.let { put("Authorization", "Bearer $it") }
    }

    const val USER_AGENT = "DMRandevuGaleri/1.0 (Android)"
}
