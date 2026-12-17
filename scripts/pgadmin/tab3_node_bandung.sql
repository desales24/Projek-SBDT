-- ============================================================================
-- TAB 3: Buka file ini di Query Tool pada server:
--   "node-bandung (PG19 Branch)" | Database: sbdt_bank
-- Pastikan Auto-Commit = ON, blok HANYA langkah yang aktif, lalu tekan F5.
-- ============================================================================


-- ----------------------------------------------------------------------------
-- SKENARIO 1: Verifikasi Parameter Node Bandung
-- ----------------------------------------------------------------------------
SELECT
    current_setting('wal_level') AS wal_level,
    current_setting('max_prepared_transactions') AS max_prepared_transactions,
    current_setting('log_checkpoints') AS log_checkpoints;


-- ----------------------------------------------------------------------------
-- SKENARIO 4: Distributed Recovery 2PC - Sisi Bandung (SS-04)
-- Kasus: Menerima transfer Rp 1.000.000 ke BDG-001 dari JKT-001
-- ----------------------------------------------------------------------------
-- [4-Pre] Cek & dokumentasikan SALDO BANDUNG SEBELUM 2PC (BDG-001 = 2000000.00)
-- [>>> 📸 AMBIL SS-04 (DATA AWAL BANDUNG) SEBELUM MENJALANKAN [4A]! <<<]
SELECT id_rekening, nama_nasabah, cabang, saldo, updated_at
FROM rekening_bandung
ORDER BY id_rekening;

-- [4A] Fase Prepare di Bandung (tambah saldo BDG-001 & simpan sebagai prepared transaction)
--      (Jalankan setelah langkah [4A] di Tab 1 Jakarta selesai)
BEGIN;
UPDATE rekening_bandung
SET saldo = saldo + 1000000, updated_at = NOW()
WHERE id_rekening = 'BDG-001';
PREPARE TRANSACTION 'tx_jkt_bdg_01';

-- [4B] Cek transaksi berstatus prepared (in-doubt) di Bandung sebelum crash
SELECT gid, prepared, owner, database
FROM pg_prepared_xacts;

-- >>> SEKARANG MATIKAN PAKSA node-bandung SAAT STATUS IN-DOUBT, LALU NYALAKAN LAGI:
--     docker kill -s SIGKILL node-bandung
--     docker start node-bandung

-- [4C] Setelah node-bandung hidup kembali (tekan F5 untuk reconnect):
-- [>>> 📸 AMBIL SS-04 (IN-DOUBT PERSISTEN PASCA-RESTART) SEBELUM COMMIT PREPARED! <<<]
-- Pastikan 'tx_jkt_bdg_01' tetap bertahan di pg_prepared_xacts!
SELECT gid, prepared, owner, database
FROM pg_prepared_xacts;

-- [4D] Selesaikan fase Commit pada node Bandung:
--      PENTING: BLOK & JALANKAN HANYA 1 BARIS INI SAJA! (Auto-Commit harus ON)
COMMIT PREPARED 'tx_jkt_bdg_01';

-- [4E-1] Pastikan pg_prepared_xacts sudah kosong (0 rows)
SELECT gid, prepared, owner, database FROM pg_prepared_xacts;

-- [4E-2] Cek saldo akhir Bandung (BDG-001 menjadi 3000000.00)
-- [>>> 📸 AMBIL SS-04 (DATA AKHIR SISI BANDUNG: BDG-001 = 3000000.00) <<<]
SELECT id_rekening, nama_nasabah, cabang, saldo, updated_at
FROM rekening_bandung
ORDER BY id_rekening;
