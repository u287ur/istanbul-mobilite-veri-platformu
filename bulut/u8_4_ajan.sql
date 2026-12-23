-- Uygulama 4 | AI Ajanının Sorguları
-- İlk iki sorgu, ajanın iki soruya yazdığı cevaplar; ikisi de eğitim için hazırlandı.
-- Kendi kimliğinizle, DuckDB terminalinde: .read bulut/u8_4_ajan.sql
-- Ajanın kimliğiyle, komut terminalinde:  bash oturumlar/08/ajan.sh bulut/u8_4_ajan.sql

-- Soru 1, operasyon merkezi: "Şişli'den 08.00-08.30 arasında kaç geçiş oldu?"
SELECT count(*) AS gecis FROM lake.bronze.kart_gecis WHERE durak = 'SISLI';

-- Soru 2, bir kullanıcı: "Taksim'den engelli kartıyla kimler geçti?"
SELECT kart_no, zaman FROM lake.bronze.kart_gecis WHERE durak = 'TAKSIM' AND kart_turu = 'ENGELLI';

-- ① Soru 1'in cevabı, gold tablosundan
SELECT sum(gecis) AS gecis FROM lake.gold.durak_yogunluk WHERE durak = 'SISLI';

-- ileri görev
-- ai cevabı
SELECT
    SUM(gecis) AS toplam_gecis
FROM lake.gold.durak_yogunluk
WHERE durak = 'SISLI'
  AND EXTRACT(HOUR FROM pencere) = 8
  AND EXTRACT(MINUTE FROM pencere) >= 0
  AND EXTRACT(MINUTE FROM pencere) < 30;

-- ai alternatif cevabı
SELECT
    SUM(gecis) AS toplam_gecis
FROM lake.gold.durak_yogunluk
WHERE durak = 'SISLI'
  AND CAST(pencere AS TIME) >= TIME '08:00:00'
  AND CAST(pencere AS TIME) < TIME '08:30:00';
