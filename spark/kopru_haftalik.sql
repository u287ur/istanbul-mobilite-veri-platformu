-- Oturum 6 | Ödev: bir hafta önceyle karşılaştırma
-- Bu dosyayı siz dolduruyorsunuz. Çalıştırma, terminalde depo kökünden:
--   bash oturumlar/06/spark.sh -f spark/kopru_haftalik.sql
-- Dosya kendi başına çalışır: ikinci kez çalıştığında aynı tabloyu verir.

-- Adım 1. lake.gold.kopru_haftalik tablosu
-- Kaynak: lake.gold.kopru_saatlik. Her köprü, gün ve saat için bir satır. Kolonlar:
--   kopru, tarih, saat, ort_arac  kaynak tablodaki gibi
--   gecen_hafta                   aynı köprüde, 7 gün önce, aynı saatteki ort_arac
--   fark                          ort_arac - gecen_hafta, bir ondalıkla
-- 7 gün önceki satırı olmayan satırlar tabloya girmez.

CREATE OR REPLACE TABLE lake.gold.kopru_haftalik
USING iceberg 
AS 
SELECT b.kopru, b.tarih, b.saat, b.ort_arac, 
       g.ort_arac AS gecen_hafta, 
       round(b.ort_arac - g.ort_arac, 1) AS fark 
FROM lake.gold.kopru_saatlik b 
JOIN lake.gold.kopru_saatlik g 
  ON b.kopru = g.kopru 
 AND g.tarih = date_sub(b.tarih, 7)
 AND b.saat = g.saat;

-- Adım 2. Bakım ekibinin sorusu: gece 03.00'te trafiği haftadan haftaya en çok oynayan köprü
-- Her köprü için saat 3 satırlarında fark'ın mutlak değerinin ortalaması (abs), büyükten küçüğe.

SELECT kopru, round(avg(abs(fark)), 1) AS ort_oynama
FROM lake.gold.kopru_haftalik
WHERE saat = 3
GROUP BY kopru
ORDER BY ort_oynama DESC;

-- Performans notu. Her sorunun altındaki Cevap satırını doldurun; satırlar -- ile başlar.
-- 1. Spark Adım 1'deki join için hangi stratejiyi seçti? Planın hangi satırında gördünüz, neden bu stratejiyi seçti?
-- Cevap: BroadcastHashJoin seçildi. Planın alttan 6. satırında gördüm. Çünkü tablonun boyutu küçük (10 MB altında) olduğu için Spark, küçük tabloyu broadcast ederek join işlemini optimize etti.
/*
EXPLAIN
SELECT b.kopru, b.tarih, b.saat, b.ort_arac, 
       g.ort_arac AS gecen_hafta, 
       round(b.ort_arac - g.ort_arac, 1) AS fark 
FROM lake.gold.kopru_saatlik b 
JOIN lake.gold.kopru_saatlik g 
  ON b.kopru = g.kopru 
 AND g.tarih = date_sub(b.tarih, 7)
 AND b.saat = g.saat;

plan
== Physical Plan ==
AdaptiveSparkPlan isFinalPlan=false
+- Project [kopru#194, tarih#195, saat#196, ort_arac#197, ort_arac#203 AS gecen_hafta#188, round((ort_arac#197 - ort_arac#203), 1) AS fark#189]
   +- BroadcastHashJoin [kopru#194, date_sub(tarih#195, 7), saat#196], [kopru#200, tarih#201, saat#202], Inner, BuildRight, false
      :- Filter ((isnotnull(kopru#194) AND isnotnull(tarih#195)) AND isnotnull(saat#196))
      :  +- BatchScan lake.gold.kopru_saatlik[kopru#194, tarih#195, saat#196, ort_arac#197] IcebergScan(table=lake.gold.kopru_saatlik, schemaId=0, snapshotId=1035813089357537116, branch=null, filters=kopru IS NOT NULL, tarih IS NOT NULL, saat IS NOT NULL, runtimeFilters=, groupedBy=) RuntimeFilters: []
      +- BroadcastExchange HashedRelationBroadcastMode(List(input[0, string, false], input[1, date, false], input[2, int, false]),false), [plan_id=502]
         +- Filter ((isnotnull(kopru#200) AND isnotnull(tarih#201)) AND isnotnull(saat#202))
            +- BatchScan lake.gold.kopru_saatlik[kopru#200, tarih#201, saat#202, ort_arac#203] IcebergScan(table=lake.gold.kopru_saatlik, schemaId=0, snapshotId=1035813089357537116, branch=null, filters=kopru IS NOT NULL, tarih IS NOT NULL, saat IS NOT NULL, runtimeFilters=, groupedBy=) RuntimeFilters: []


Time taken: 0.202 seconds, Fetched 1 row(s)
*/
-- 2. lake.gold.kopru_haftalik kaç dosyadan oluşuyor? Bu tabloya partition ekler miydiniz? Neden?
-- Cevap: 1 dosyadan oluşuyor. Bu tabloya partition eklemezdim çünkü tablo küçük boyutlu ve tek bir dosya halinde, partition eklemek gereksiz karmaşıklık yaratır ve performans kazancı sağlamaz.
/*
SELECT count(*) AS dosya, round(avg(file_size_in_bytes) / 1024, 1) AS ort_kb 
FROM lake.gold.kopru_haftalik.files;

dosya   ort_kb
1       262.5
Time taken: 0.453 seconds, Fetched 1 row(s)
*/
-- 3. Adım 2'nin sonucuna göre bakım ekibi geçen haftanın gece trafiğine hangi köprüde en az güvenebilir?
-- Cevap: Yavuz Sultan Selim Köprüsü. Çünkü bu köprüde gece 03.00'teki trafiğin haftadan haftaya oynama ortalaması en yüksek (13.1) ve bu da trafiğin en az öngörülebilir olduğunu gösteriyor.
/*
kopru                           ort_oynama
Yavuz Sultan Selim Köprüsü      13.1
Haliç Köprüsü                   7.2
15 Temmuz Şehitler Köprüsü      6.0
Fatih Sultan Mehmet Köprüsü     5.5
Galata Köprüsü                  4.5
*/