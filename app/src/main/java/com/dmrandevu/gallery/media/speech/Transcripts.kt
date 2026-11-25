package com.dmrandevu.gallery.media.speech

import android.content.Context
import android.media.MediaCodec
import android.media.MediaExtractor
import android.media.MediaFormat
import android.media.MediaMuxer
import com.dmrandevu.gallery.data.GalleryRepository
import com.dmrandevu.gallery.data.UnauthorizedException
import com.dmrandevu.gallery.media.censor.TimedWord
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.Deferred
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.ExperimentalCoroutinesApi
import kotlinx.coroutines.SupervisorJob
import kotlinx.coroutines.async
import okhttp3.OkHttpClient
import okhttp3.Request
import java.io.File
import java.nio.ByteBuffer

/**
 * Dışa aktarmada konuşmanın nereden geleceği; [VideoExporter] bunu altyazı da, küfür filtresi de
 * için soruyor.
 *
 * Arayüz, çünkü dışa aktarma testleri sunucuya gitmeden altyazının basıldığını ve küfrün
 * biplendiğini sınayabilmeli.
 */
fun interface Transcriber {
    /** [input] dışa aktarılan videonun kendisi. Konuşma yoksa boş; alınamazsa fırlatır. */
    suspend fun transcribe(input: File, source: SpeechSource): List<TimedWord>

    companion object {
        /** Konuşmayı hiç dinlemeyecek bir dışa aktarıcı için (testler). İstenirse açıkça bozulur. */
        val NONE = Transcriber { _, _ -> throw IllegalStateException("This exporter has no transcriber") }
    }
}

/** Konuşması istenen video: hangi videonun, hangi hesabın. */
data class SpeechSource(
    /** Videonun ham adresi; konuşma bununla önbellekte bulunuyor. */
    val mediaUrl: String,
    /** Sunucu yalnızca oturumun kendi hesabına ait videoyu yazıya döküyor. */
    val salonId: String
)

/**
 * Videoların konuşması, sunucudan alınmış ve videonun adresine göre saklanmış.
 *
 * NEDEN TEK YERDE: aynı video hem oynatılırken (altyazı ekranda görünsün diye) hem dışa aktarılırken
 * (altyazı basılsın, küfür biplensin diye) yazıya dökülmeli. İkisi de buradan istiyor: oynatırken başlamış bir istek dışa aktarmada
 * bekleniyor, bitmiş olanın sonucu hemen geliyor — operatör ikinci kez beklemiyor, sunucu ikinci kez
 * ödemiyor. Başarısız olan saklanmıyor; bir sonraki istek yeniden deniyor.
 *
 * İş, onu isteyenden bağımsız bir kapsamda yürüyor: operatör video bitmeden kaydırıp geçerse istek
 * yarıda kalmıyor, geri döndüğünde altyazı hazır.
 */
class Transcripts(
    private val context: Context,
    private val repository: GalleryRepository,
    private val client: OkHttpClient
) {
    private val scope = CoroutineScope(SupervisorJob() + Dispatchers.IO)

    // Erişim sırasına göre; en eski bitmiş olanlar düşüyor.
    private val jobs = object : LinkedHashMap<String, Deferred<List<TimedWord>>>(16, 0.75f, true) {
        override fun removeEldestEntry(eldest: MutableMap.MutableEntry<String, Deferred<List<TimedWord>>>) =
            size > MAX_ENTRIES && eldest.value.isCompleted
    }

    /**
     * [mediaUrl]'deki videonun konuşması. [video] elde varsa (dışa aktarma) o kullanılıyor, yoksa
     * (oynatma) video indiriliyor.
     */
    suspend fun words(mediaUrl: String, salonId: String, video: File? = null): List<TimedWord> {
        val job = synchronized(jobs) {
            jobs[mediaUrl]?.takeUnless { it.isCancelled }
                ?: scope.async { fetch(mediaUrl, salonId, video) }.also { jobs[mediaUrl] = it }
        }
        return job.await()
    }

    /** Elde bitmiş bir sonuç varsa hemen, yoksa null; bekletmiyor. */
    @OptIn(ExperimentalCoroutinesApi::class)
    fun cached(mediaUrl: String): List<TimedWord>? = synchronized(jobs) {
        jobs[mediaUrl]?.takeIf { it.isCompleted && !it.isCancelled }
    }?.getCompleted()

    private suspend fun fetch(mediaUrl: String, salonId: String, video: File?): List<TimedWord> {
        val dir = File(context.cacheDir, "$WORK_DIR/${System.nanoTime()}").apply { mkdirs() }
        try {
            val source = video?.takeIf { it.exists() } ?: File(dir, "video.mp4").also { download(mediaUrl, it) }
            val audio = File(dir, "audio.m4a")
            val upload = when (runCatching { AudioTrackCopy.copy(source, audio) }.getOrNull()) {
                true -> audio
                // Ses izi yok: söylenecek bir şey de yok.
                false -> return emptyList()
                // Kapsayıcıya kopyalanamayan bir ses biçimi: videonun kendisi gidiyor (OpenAI mp4'ü
                // de okuyor), yeter ki sunucunun 25 MB sınırına sığsın.
                null -> source.takeIf { it.length() <= MAX_UPLOAD_BYTES }
                    ?: throw IllegalStateException("Audio track could not be copied and the video is too large")
            }
            return repository.transcribe(salonId, upload)
        } finally {
            dir.deleteRecursively()
        }
    }

    private fun download(mediaUrl: String, target: File) {
        val request = Request.Builder().url(repository.proxyUrl(mediaUrl)).build()
        client.newCall(request).execute().use { response ->
            if (response.code == 401) throw UnauthorizedException()
            if (!response.isSuccessful) throw IllegalStateException("HTTP ${response.code}")
            val body = response.body ?: throw IllegalStateException("Empty body")
            target.outputStream().use { out -> body.byteStream().copyTo(out) }
        }
    }

    private companion object {
        const val WORK_DIR = "transcribe"
        const val MAX_ENTRIES = 64
        const val MAX_UPLOAD_BYTES = 24L * 1024 * 1024
    }
}

/**
 * Bir videonun ses izini, yeniden kodlamadan ayrı bir m4a dosyasına kopyalar.
 *
 * NEDEN: sunucuya videonun tamamını değil yalnızca sesini göndermek — dakikası ~1 MB, video ise
 * onlarca megabayt olabiliyor ve OpenAI 25 MB'tan büyüğünü almıyor. Örnekler olduğu gibi taşındığı
 * için iş bir saniye sürmüyor.
 */
object AudioTrackCopy {
    /** Kopyaladıysa true, videoda ses izi yoksa false; biçim kapsayıcıya sığmıyorsa fırlatır. */
    fun copy(video: File, output: File): Boolean {
        val extractor = MediaExtractor()
        try {
            extractor.setDataSource(video.absolutePath)
            val track = (0 until extractor.trackCount).firstOrNull {
                extractor.getTrackFormat(it).getString(MediaFormat.KEY_MIME)?.startsWith("audio/") == true
            } ?: return false
            val format = extractor.getTrackFormat(track)
            extractor.selectTrack(track)

            val muxer = MediaMuxer(output.absolutePath, MediaMuxer.OutputFormat.MUXER_OUTPUT_MPEG_4)
            try {
                val target = muxer.addTrack(format)
                muxer.start()
                val capacity = if (format.containsKey(MediaFormat.KEY_MAX_INPUT_SIZE)) {
                    format.getInteger(MediaFormat.KEY_MAX_INPUT_SIZE)
                } else {
                    DEFAULT_SAMPLE_BYTES
                }
                val buffer = ByteBuffer.allocate(capacity)
                val info = MediaCodec.BufferInfo()
                while (true) {
                    val size = extractor.readSampleData(buffer, 0)
                    if (size < 0) break
                    info.set(0, size, extractor.sampleTime, 0)
                    muxer.writeSampleData(target, buffer, info)
                    extractor.advance()
                }
                muxer.stop()
            } finally {
                muxer.release()
            }
            return true
        } finally {
            extractor.release()
        }
    }

    private const val DEFAULT_SAMPLE_BYTES = 1 shl 20
}
