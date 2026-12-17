-- ============================================================================
-- TAB 2: Buka file ini di Query Tool pada server:
--   "node-jakarta-replica (PG19 Standby)" | Database: sbdt_bank
-- Pastikan Auto-Commit = ON, blok HANYA langkah yang aktif, lalu tekan F5.
-- ============================================================================


-- ----------------------------------------------------------------------------
-- SKENARIO 1 & 2: Verifikasi Status Standby & Hasil Replikasi
-- ----------------------------------------------------------------------------
-- [1A] Pastikan node ini Standby (is_standby = t) & lihat data tereplikasi
SELECT
    pg_is_in_recovery() AS is_standby,
    id_rekening,
    nama_nasabah,
    cabang,
    saldo,
    updated_at
FROM rekening_jakarta
ORDER BY id_rekening;


-- ----------------------------------------------------------------------------
-- SKENARIO 5: Fault Tolerance & Failover - SEBELUM vs SESUDAH PROMOSI (SS-05)
-- PENTING: Jalankan Skenario 5 HANYA SETELAH Skenario 1-4 selesai!
-- ----------------------------------------------------------------------------
-- >>> LANGKAH SEBELUMNYA DI TERMINAL: matikan node utama:
--     docker stop node-jakarta-primary

-- [5A] Pastikan replika masih dalam mode Standby (is_standby = t) sebelum promosi
SELECT pg_is_in_recovery() AS is_standby;

-- [5B] Uji penolakan tulis saat masih menjadi Replika
-- [>>> 📸 AMBIL SS-05a (SEBELUM PROMOSI) SAAT ERROR READ-ONLY INI MUNCUL! <<<]
-- PENTING: Ambil SS error ini SEBELUM menjalankan [5C] pg_promote()!
INSERT INTO rekening_jakarta (id_rekening, nama_nasabah, saldo)
VALUES ('JKT-004', 'Gita Lestari', 1800000.00);

-- [5C] Promosikan Replika menjadi Primary baru langsung dari pgAdmin!
--      (Atau lewat terminal: docker exec -u postgres node-jakarta-replica pg_ctl promote -D /var/lib/postgresql/19/docker)
SELECT pg_promote() AS promoted;

-- [5D] Pastikan status sudah berubah menjadi Primary (is_standby = f)
SELECT pg_is_in_recovery() AS is_standby;

-- [5E] Uji tulis nasabah baru JKT-004 setelah promosi & lihat tabel akhir
-- [>>> 📸 AMBIL SS-05b (SESUDAH PROMOSI) SAAT JKT-004 TAMPIL DI TABEL AKHIR <<<]
INSERT INTO rekening_jakarta (id_rekening, nama_nasabah, saldo)
VALUES ('JKT-004', 'Gita Lestari', 1800000.00);

SELECT id_rekening, nama_nasabah, cabang, saldo, updated_at
FROM rekening_jakarta
ORDER BY id_rekening;
