package com.dmrandevu.gallery.media.title

/**
 * Videonun başına konan başlığın biçimi: görünüşü ve belirirken yaptığı efekt birlikte.
 *
 * NEDEN BİRKAÇ TANE: sahibinin örneği (Reels'te bir haber sayfası) kırmızı köşeli bir parantezin
 * arkasından kayan beyaz kutulardı ([BRACKET]). Aynı iş, yani ilk saniyede gözü videonun konusuna
 * çekmek, başka sayfalarda başka kalıplarla yapılıyor; operatör videoya göre seçiyor.
 *
 * [id] tercihlerde saklanan değer; Android ile iOS aynı dizgeyi yazıyor. DEĞİŞTİRİLMEZ: bir
 * kimliği yeniden adlandırmak, onu seçmiş herkesi sessizce varsayılana döndürür.
 */
enum class TitleStyle(val id: String) {
    /** Solda kırmızı bir bant, her satır kendi beyaz kutusunda; yazı bandın arkasından kayarak çıkıyor. */
    BRACKET("koseli"),

    /** Sarı kutular, siyah yazı; her satır soldan sağa fosforlu kalemle çizilir gibi açılıyor. */
    HIGHLIGHT("fosforlu"),

    /** Kutusuz, siyah konturlu iri beyaz yazı; kelimeler sırayla büyüyüp yerine oturuyor. */
    POP("patlama"),

    /** Ortalı kırmızı kutular, beyaz yazı; blok büyükten çarparak geliyor, bir an parlayıp titriyor. */
    FLASH("flas");

    companion object {
        val DEFAULT = BRACKET

        /** Tanınmayan ya da hiç yazılmamış bir değer, sahibinin örneğine düşer. */
        fun fromId(id: String?): TitleStyle = entries.firstOrNull { it.id == id } ?: DEFAULT
    }
}

/**
 * Başlığın elle verilmiş yeri: bloğun sol üst köşesi, karenin eni ve boyuna oranla (0..1).
 * Başlık sayfasındaki önizlemede sürüklenerek veriliyor.
 */
data class TitlePosition(val x: Double, val y: Double)

/**
 * Bir videoya basılacak başlık: operatörün yazdığı ([TitleText.normalize] edilmiş) metin, biçimi ve
 * elle verilmişse yeri; null ise yerini kendisi buluyor ([TitleLayout.autoTop]).
 */
data class VideoTitle(val text: String, val style: TitleStyle, val position: TitlePosition? = null)
