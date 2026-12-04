# Cihaz Kontrol

İkinci el iPhone almadan önce kabloyla ön kontrol yapan macOS uygulaması.

*Cihaz Kontrol is a macOS app for inspecting a used iPhone over a cable before buying it. The interface is in Turkish.*

> **Erken aşama.** Henüz paketlenmiş bir sürüm yok; kaynaktan derlenir. Sonuçlar yol göstericidir, cihazın sorunsuz olduğunu garanti etmez.

## Neleri kontrol eder

**Kablodan okunanlar:** model, depolama, iOS sürümü, cihaz türü (sıfır, yenilenmiş, değişim), satış bölgesi, IMEI, aktivasyon, iPhone'umu Bul, pil sağlığı, şarj döngüsü ve okunabildiğinde pil ile kamera modüllerinin üretim tarihi.

**Senin yaptığın kontroller:** BTK IMEI kaydı, Apple garanti sorgusu, operatör kilidi, kendi SIM'inle arama, Face ID / Touch ID, True Tone, parça ve servis geçmişi. Uygulama ilgili numarayı panoya kopyalayıp resmî sayfayı açar; sonucu sen işaretlersin.

## Rapor

Rapor panoya metin olarak kopyalanabilir (⇧⌘C) ya da PDF olarak kaydedilebilir (⌘S).

## Gereksinimler

- macOS 14 veya üzeri
- Swift 5.9 veya üzeri (Xcode ya da Command Line Tools)
- [libimobiledevice](https://libimobiledevice.org): `brew install libimobiledevice`

## Çalıştırma

```bash
scripts/build-app.sh --open
```

Betik testleri çalıştırır, `dist/Cihaz Kontrol.app` paketini yerel (ad-hoc) imzayla oluşturur ve açar.

iPhone'u kabloyla bağla, kilidini aç ve **Güven**'e dokun.

Yalnızca testler:

```bash
swift test
```

## Gizlilik

Uygulama ağ isteği yapmaz; cihazdan okunan bilgiler Mac'inde kalır. BTK ve Apple sayfaları tarayıcında açılır; oraya yapıştırdığın bilgi ilgili siteye gider. Kopyalanan ya da PDF olarak kaydedilen rapor seri numarası ve IMEI içerir, paylaşırken dikkat et.

## Bilinen eksikler

- "Yalnızca eSIM" uyarısı ABD modelleri ve iPhone Air için çalışır; eSIM'e geçen diğer ülke modelleri henüz işaretlenmiyor.
- Cevaplar kaydedilmez; uygulama kapanınca silinir.
- `libimobiledevice` uygulamaya gömülü değil, ayrıca kurulmalı.

## Lisans

[MIT](LICENSE).

`libimobiledevice` bu depoya dahil değildir; uygulama onun komut satırı araçlarını ayrı süreç olarak çalıştırır. Kendi lisansı geçerlidir.

Bu proje Apple Inc. ile bağlantılı değildir. iPhone, Face ID, Touch ID ve True Tone, Apple Inc.'in ticari markalarıdır.
