package com.dmrandevu.gallery.media.frame

import android.content.Context
import android.opengl.GLES20
import androidx.media3.common.VideoFrameProcessingException
import androidx.media3.common.util.GlProgram
import androidx.media3.common.util.GlUtil
import androidx.media3.common.util.Size
import androidx.media3.common.util.UnstableApi
import androidx.media3.effect.BaseGlShaderProgram
import androidx.media3.effect.GlEffect
import androidx.media3.effect.GlShaderProgram
import kotlin.math.max

/**
 * Videoyu ortalayıp 9:16 bir kareye koyar; boşluğu [fill] kapatır ([VerticalFrame]).
 *
 * EN SONDA ÇALIŞIYOR: yüz/plaka mozaiği, altyazı, başlık ve filigran önce videonun kendi karesine
 * basılıyor, çerçeve ondan sonra. Oynatıcıda görülen her şey video alanında birebir aynı kalıyor;
 * bantlar yalnızca dolgu.
 *
 * Zaten 9:16 bir karede efekt hiçbir şey yapmıyor ([isNoOp]); dışa aktarma o durumda onu hiç
 * eklemiyor da (bkz. VideoExporter).
 */
@UnstableApi
class VerticalFrameEffect(private val fill: VerticalFill) : GlEffect {

    override fun toGlShaderProgram(context: Context, useHdr: Boolean): GlShaderProgram =
        VerticalFrameShaderProgram(useHdr, fill)

    override fun isNoOp(inputWidth: Int, inputHeight: Int): Boolean =
        VerticalFrame.plan(inputWidth, inputHeight) == null
}

/**
 * Tek geçiş: video dikdörtgeninin içi kaynaktan, dışı düz renk ya da kaynağın kareyi kaplayacak
 * kadar büyütülmüş, dokuza dokuz örnekle bulanıklaştırılmış hâli.
 *
 * NEDEN TEK GEÇİŞTE BULANIKLIK: ayrı bir küçültme/bulanıklık geçişi kendi doku ve çerçeve
 * tamponlarını ister; arka plan zaten üç kata kadar büyütülmüş olduğundan seyrek örnekler (çıktıda
 * ~10 piksel, kaynakta ~3) çift doğrusal süzgeçle yumuşak birleşiyor. Örnekler yalnızca bantlarda
 * alınıyor.
 */
@UnstableApi
private class VerticalFrameShaderProgram(
    useHdr: Boolean,
    private val fill: VerticalFill
) : BaseGlShaderProgram(useHdr, /* texturePoolCapacity= */ 1) {

    private val glProgram = try {
        GlProgram(VERTEX_SHADER, FRAGMENT_SHADER)
    } catch (e: GlUtil.GlException) {
        throw VideoFrameProcessingException(e)
    }

    init {
        glProgram.setBufferAttribute(
            "aFramePosition",
            GlUtil.getNormalizedCoordinateBounds(),
            GlUtil.HOMOGENEOUS_COORDINATE_VECTOR_SIZE
        )
    }

    override fun configure(inputWidth: Int, inputHeight: Int): Size {
        val plan = VerticalFrame.plan(inputWidth, inputHeight)
            ?: VerticalFrame.Plan(inputWidth, inputHeight, 0, 0, inputWidth, inputHeight)
        val w = plan.width.toFloat()
        val h = plan.height.toFloat()
        // Video dikdörtgeni, çıktının 0..1 doku koordinatlarında. GL y'yi aşağıdan sayıyor; plan
        // yukarıdan. Dikdörtgen ortalı olduğundan ikisi ancak bir pikselin yuvarlamasında ayrışıyor,
        // yine de doğru yönde çevriliyor.
        val bottom = (plan.height - plan.videoTop - plan.videoHeight) / h
        glProgram.setFloatsUniform("uVideoMin", floatArrayOf(plan.videoLeft / w, bottom))
        glProgram.setFloatsUniform(
            "uVideoMax",
            floatArrayOf((plan.videoLeft + plan.videoWidth) / w, bottom + plan.videoHeight / h)
        )
        // Arka plan: kaynak kareyi kaplayacak kadar büyütülmüş ve ortalanmış ("cover").
        val cover = max(w / inputWidth, h / inputHeight)
        val coveredWidth = inputWidth * cover
        val coveredHeight = inputHeight * cover
        glProgram.setFloatsUniform("uCoverScale", floatArrayOf(w / coveredWidth, h / coveredHeight))
        glProgram.setFloatsUniform(
            "uCoverOffset",
            floatArrayOf((coveredWidth - w) / 2 / coveredWidth, (coveredHeight - h) / 2 / coveredHeight)
        )
        val step = VerticalFrame.BLUR_STEP * w
        glProgram.setFloatsUniform("uStep", floatArrayOf(step / coveredWidth, step / coveredHeight))
        glProgram.setFloatUniform("uBlur", if (fill == VerticalFill.BLUR) 1f else 0f)
        glProgram.setFloatUniform("uDim", VerticalFrame.BLUR_DIM)
        val c = if (fill == VerticalFill.WHITE) 1f else 0f
        glProgram.setFloatsUniform("uFill", floatArrayOf(c, c, c, 1f))
        return Size(plan.width, plan.height)
    }

    override fun drawFrame(inputTexId: Int, presentationTimeUs: Long) {
        try {
            glProgram.use()
            glProgram.setSamplerTexIdUniform("uTexSampler", inputTexId, /* texUnitIndex= */ 0)
            glProgram.bindAttributesAndUniforms()
            GLES20.glDrawArrays(GLES20.GL_TRIANGLE_STRIP, /* first= */ 0, /* count= */ 4)
            GlUtil.checkGlError()
        } catch (e: GlUtil.GlException) {
            throw VideoFrameProcessingException(e, presentationTimeUs)
        }
    }

    override fun release() {
        super.release()
        try {
            glProgram.delete()
        } catch (e: GlUtil.GlException) {
            throw VideoFrameProcessingException(e)
        }
    }

    private companion object {
        val VERTEX_SHADER = """
            #version 100
            attribute vec4 aFramePosition;
            varying vec2 vTexSamplingCoord;
            void main() {
              gl_Position = aFramePosition;
              vTexSamplingCoord = vec2(aFramePosition.x * 0.5 + 0.5, aFramePosition.y * 0.5 + 0.5);
            }
        """.trimIndent()

        // highp: 1920 piksellik bir kenarda mediump'ın kesinliği piksel sınırında.
        val FRAGMENT_SHADER = """
            #version 100
            precision highp float;
            uniform sampler2D uTexSampler;
            uniform vec2 uVideoMin;
            uniform vec2 uVideoMax;
            uniform vec2 uCoverScale;
            uniform vec2 uCoverOffset;
            uniform vec2 uStep;
            uniform vec4 uFill;
            uniform float uBlur;
            uniform float uDim;
            varying vec2 vTexSamplingCoord;

            void main() {
              vec2 uv = vTexSamplingCoord;
              if (uv.x >= uVideoMin.x && uv.x <= uVideoMax.x && uv.y >= uVideoMin.y && uv.y <= uVideoMax.y) {
                gl_FragColor = texture2D(uTexSampler, (uv - uVideoMin) / (uVideoMax - uVideoMin));
                return;
              }
              if (uBlur < 0.5) {
                gl_FragColor = uFill;
                return;
              }
              vec2 centre = uv * uCoverScale + uCoverOffset;
              vec3 sum = vec3(0.0);
              float total = 0.0;
              for (int i = -4; i <= 4; i++) {
                for (int j = -4; j <= 4; j++) {
                  float weight = exp(-float(i * i + j * j) / 8.0);
                  vec2 at = clamp(centre + vec2(float(i), float(j)) * uStep, 0.0, 1.0);
                  sum += texture2D(uTexSampler, at).rgb * weight;
                  total += weight;
                }
              }
              gl_FragColor = vec4(sum / total * uDim, 1.0);
            }
        """.trimIndent()
    }
}
