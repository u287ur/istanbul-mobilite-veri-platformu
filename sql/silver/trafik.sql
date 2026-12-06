.pager off
-- Oturum 4 ödevi | Trafik silver tablosu: Ocak'ın backfill'i ve API'nin iki günü
-- Çalıştırma: DuckDB'de .read sql/silver/trafik.sql
-- Dosya kendi başına çalışır: kullandığı görünümü ve tabloyu kendisi tanımlar.
-- Dosya ikinci kez çalıştığında tablo değişmez: satır sayısı, araç toplamı ve snapshot sayısı aynı kalır.
-- Dosya lake.silver.trafik tablosunu silmez; tablo yoksa kurar.
-- Ödevin adımları ödev belgesinde ve oturumlar/04/OKU-BENI.md dosyasının "Ödev" bölümündedir.

-- Adım 1: API yanıtlarının tipli görünümü. veri/api/trafik_1_subat ve veri/api/trafik_2_subat klasörlerinin
-- bütün dosyalarını okur.
CREATE OR REPLACE VIEW trafik_api AS
SELECT r.DATE_TIME::TIMESTAMP AS DATE_TIME,
       r.GEOHASH,
       r.LATITUDE::DOUBLE AS LATITUDE,
       r.LONGITUDE::DOUBLE AS LONGITUDE,
       r.MINIMUM_SPEED::BIGINT AS MINIMUM_SPEED,
       r.MAXIMUM_SPEED::BIGINT AS MAXIMUM_SPEED,
       r.AVERAGE_SPEED::BIGINT AS AVERAGE_SPEED,
       r.NUMBER_OF_VEHICLES::BIGINT AS NUMBER_OF_VEHICLES,
       parse_filename(filename) AS _kaynak_dosya,
       strptime(left(parse_filename(filename), 16), '%Y-%m-%dT%H-%M') AS _cekim_zamani
FROM (SELECT unnest(result.records) AS r, filename
      FROM read_json('veri/api/trafik_*_*/*.json', filename = true));

-- Adım 2: silver trafik tablosu. Yoksa kurulur.
CREATE TABLE IF NOT EXISTS lake.silver.trafik (
    DATE_TIME TIMESTAMP,
    GEOHASH VARCHAR,
    LATITUDE DOUBLE,
    LONGITUDE DOUBLE,
    MINIMUM_SPEED BIGINT,
    MAXIMUM_SPEED BIGINT,
    AVERAGE_SPEED BIGINT,
    NUMBER_OF_VEHICLES BIGINT,
    _kaynak_dosya VARCHAR,
    _cekim_zamani TIMESTAMP)
PARTITIONED BY (month(DATE_TIME));

-- Adım 3: Ocak'ın backfill'i. lake.bronze.trafik tablosunun Ocak satırları MERGE ile gelir.
MERGE INTO lake.silver.trafik AS t
USING (SELECT * EXCLUDE (_yukleme_zamani), _yukleme_zamani::TIMESTAMP AS _cekim_zamani
FROM lake.bronze.trafik 
WHERE _kaynak_dosya = 'trafik_2024_01.csv.gz'
      QUALIFY row_number() OVER 
      (PARTITION BY DATE_TIME, GEOHASH ORDER BY _cekim_zamani DESC) = 1) AS a
ON t.date_time = a.DATE_TIME AND t.GEOHASH = a.GEOHASH
WHEN MATCHED AND a._cekim_zamani > t._cekim_zamani THEN UPDATE BY NAME
WHEN NOT MATCHED THEN INSERT BY NAME;

-- Adım 4: API kayıtları MERGE ile gelir.
MERGE INTO lake.silver.trafik AS t
USING (SELECT * FROM trafik_api 
      QUALIFY row_number() OVER 
      (PARTITION BY DATE_TIME, GEOHASH ORDER BY _cekim_zamani DESC) = 1) AS a
ON t.date_time = a.DATE_TIME AND t.GEOHASH = a.GEOHASH
WHEN MATCHED AND a._cekim_zamani > t._cekim_zamani THEN UPDATE BY NAME
WHEN NOT MATCHED THEN INSERT BY NAME;

-- Adım 5: kontrol. Güne göre satır ve araç sayısı.

SELECT 
CASE 
    WHEN DATE_TIME < TIMESTAMP '2024-02-01' THEN 'Ocak'
    ELSE day(DATE_TIME) || ' Şubat'
END AS donem,
COUNT(*) AS satir_sayisi,
SUM(NUMBER_OF_VEHICLES) AS arac_sayisi
FROM lake.silver.trafik
GROUP BY donem
ORDER BY
    CASE
        WHEN donem = 'Ocak' THEN 0
        ELSE CAST(split_part(donem, ' ', 1) AS INTEGER)
    END
;
SELECT COUNT(*) AS snapshot_sayisi
FROM iceberg_snapshots('lake.silver.trafik');


-- ileri görev:
SELECT
    DATE_TIME,
    GEOHASH,
    _cekim_zamani,
    COUNT(*) AS tekrar_sayisi
FROM trafik_api
GROUP BY DATE_TIME, GEOHASH, _cekim_zamani
HAVING COUNT(*) > 1
ORDER BY _cekim_zamani, DATE_TIME, GEOHASH;

WITH tekrar_eden AS (
    SELECT
        DATE_TIME,
        GEOHASH,
        _cekim_zamani
    FROM trafik_api
    GROUP BY DATE_TIME, GEOHASH, _cekim_zamani
    HAVING COUNT(*) > 1
)
SELECT
    a.DATE_TIME,
    a.GEOHASH,
    a._cekim_zamani,
    a._kaynak_dosya
FROM trafik_api AS a
INNER JOIN tekrar_eden AS m
    ON a.DATE_TIME = m.DATE_TIME
    AND a.GEOHASH = m.GEOHASH
    AND a._cekim_zamani = m._cekim_zamani
ORDER BY a.DATE_TIME, a.GEOHASH, a._kaynak_dosya;
