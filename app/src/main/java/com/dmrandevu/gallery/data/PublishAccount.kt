package com.dmrandevu.gallery.data

/**
 * API ile paylaşımın (sunucudaki sıra ve onun zamanlayıcısı) açık olduğu Instagram hesapları.
 *
 * NEDEN ŞİMDİLİK YALNIZCA trafik_cezasi: Instagram'a API ile Reels yayınlamak Meta'nın
 * `instagram_business_content_publish` iznini istiyor. Uygulama bu izni henüz Meta'nın
 * incelemesinden (App Review, "Advanced Access") geçirmedi; incelemesiz izin yalnızca Meta
 * uygulamasında rolü olan hesaplarda çalışıyor, o da sahibin kendi hesabı. Öteki hesaplar izin
 * alındıktan sonra buraya ve sunucunun izin listesine eklenecek.
 *
 * NEDEN SUNUCU DA AYRICA BAKIYOR: bu liste yalnızca düğmeyi ve ayar bölümünü gizliyor; videoyu
 * sıraya alan ve yayınlayan sunucu kendi listesine bakmadan hiçbir şey yapmıyor. Eski bir sürüm
 * ya da elle yazılmış bir istek başka bir hesabın adına paylaşamaz.
 *
 * NEDEN [IhbarAccount] KULLANILMIYOR: bugün ikisi aynı hesabı gösteriyor ama sebepleri farklı.
 * İhbar hattı tek bir hesaba bağlı ve öyle kalacak; bu liste ise Meta izni geldikçe büyüyecek.
 * Biri değişince öbürü sessizce değişmemeli.
 */
object PublishAccount {

    /** Kullanıcı adları, @ olmadan, küçük harfle. */
    val HANDLES: Set<String> = setOf("trafik_cezasi")

    /** Aynı hesapların sayısal Instagram kimlikleri. */
    val IG_IDS: Set<String> = setOf("17841468848724091")

    /**
     * Gezilen hesapta API paylaşımı açık mı?
     *
     * Hem adı hem sayısal kimliği kabul ediyor ve ad karşılaştırmasında harf durumuna bakmıyor;
     * gerekçeler [IhbarAccount.matches] ile aynı. `lowercase()` PARAMETRESİZ: Türkçe yerelinde
     * "I" harfi noktasız "ı"ya düşmesin, "TRAFIK_CEZASI" yazan sahip düğmeyi kaybetmesin.
     */
    fun matches(account: String?): Boolean {
        val normalized = account?.trim()?.removePrefix("@")?.trim()?.lowercase() ?: return false
        if (normalized.isEmpty()) return false
        return normalized in HANDLES || normalized in IG_IDS
    }
}
