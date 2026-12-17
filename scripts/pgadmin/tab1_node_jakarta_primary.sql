-- ============================================================================
-- TAB 1: Buka file ini di Query Tool pada server:
--   "node-jakarta-primary (PG19 Primary)" | Database: sbdt_bank
-- Catatan pgAdmin Data Output:
--   Setiap 1 blok SELECT di bawah menghasilkan 1 tabel utuh di Data Output.
--   Pastikan Auto-Commit = ON, blok HANYA langkah yang aktif, lalu tekan F5.
-- ============================================================================


-- ----------------------------------------------------------------------------
-- SKENARIO 1: Cluster, Parameter Kunci, & Status Replikasi (SS-01)
-- ----------------------------------------------------------------------------
-- [1A] Cek versi PostgreSQL & parameter kunci dalam 1 tabel
SELECT
    version(),
    current_setting('wal_level') AS wal_level,
    current_setting('max_prepared_transactions') AS max_prepared_transactions,
    current_setting('log_checkpoints') AS log_checkpoints;

-- [1B] Verifikasi replika aktif & streaming di pg_stat_replication
-- [>>> 📸 AMBIL SS-01 SAAT HASIL [1B] MUNCUL + TERMINAL "docker compose ps" <<<]
SELECT
    pid,
    usename,
    application_name,
    client_addr,
    state,
    sync_state,
    sent_lsn,
    write_lsn,
    flush_lsn,
    replay_lsn
FROM pg_stat_replication;

-- [1C] Pastikan Primary (is_standby = f) & lihat saldo awal Jakarta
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
-- SKENARIO 2: Logging (WAL LSN) & Checkpoint - SEBELUM vs SESUDAH (SS-02)
-- ----------------------------------------------------------------------------
-- [2A] Cek LSN & statistik checkpoint SEBELUM transaksi (1 tabel lengkap)
-- [>>> 📸 AMBIL SS-02 (SEBELUM) SEKARANG SEBELUM MENJALANKAN [2B] & [2C]! <<<]
SELECT
    pg_current_wal_lsn() AS lsn_sebelum,
    num_timed,
    num_requested,
    num_done,
    buffers_written
FROM pg_stat_checkpointer;

-- [2B] Jalankan transaksi tulis (setor Rp 100.000 ke JKT-001) & cek LSN bergeser
UPDATE rekening_jakarta
SET saldo = saldo + 100000, updated_at = NOW()
WHERE id_rekening = 'JKT-001';

-- [2C] Pemicu Checkpoint manual (BLOK & JALANKAN HANYA 1 BARIS INI SAJA)
CHECKPOINT;

-- [2D] Cek LSN & kenaikan num_requested SESUDAH transaksi + CHECKPOINT
-- [>>> 📸 AMBIL SS-02 (SESUDAH) SEKARANG! Bandingkan lsn & num_requested dg SS-02 (SEBELUM) <<<]
SELECT
    pg_current_wal_lsn() AS lsn_sesudah,
    num_timed,
    num_requested,
    num_done,
    buffers_written
FROM pg_stat_checkpointer;


-- ----------------------------------------------------------------------------
-- SKENARIO 3: Local Crash Recovery - Committed vs Uncommitted (SS-03)
-- ----------------------------------------------------------------------------
-- [3-Pre] Cek & dokumentasikan SALDO SEBELUM CRASH (JKT-002=3 jt, JKT-003=2,5 jt)
-- [>>> 📸 AMBIL SS-03 (DATA AWAL) SEKARANG SEBELUM MENJALANKAN [3A] & [3B]! <<<]
SELECT id_rekening, nama_nasabah, cabang, saldo, updated_at
FROM rekening_jakarta
ORDER BY id_rekening;

-- [3A] Transaksi COMMITTED (sah): potong saldo JKT-002 Rp 500.000 lalu COMMIT
BEGIN;
UPDATE rekening_jakarta
SET saldo = saldo - 500000, updated_at = NOW()
WHERE id_rekening = 'JKT-002';
COMMIT;

-- [3B] Transaksi UNCOMMITTED (menggantung): potong saldo JKT-003 Rp 500.000 TANPA COMMIT!
--      Jalankan 2 baris ini saja, JANGAN jalankan COMMIT/ROLLBACK.
BEGIN;
UPDATE rekening_jakarta
SET saldo = saldo - 500000, updated_at = NOW()
WHERE id_rekening = 'JKT-003';

-- >>> (OPSIONAL) Pindah ke Tab 1B untuk melihat & SS status 'idle in transaction'.
-- >>> SEKARANG LAKUKAN CRASH PAKSA DI TERMINAL:
--     docker kill -s SIGKILL node-jakarta-primary
--     docker start node-jakarta-primary
--     docker logs node-jakarta-primary --tail 25
-- [>>> 📸 AMBIL SS-03a DI TERMINAL SAAT MENAMPILKAN LOG RECOVERY PASCA-SIGKILL <<<]

-- [3C] Setelah node-jakarta-primary hidup kembali (tekan F5 untuk reconnect):
-- [>>> 📸 AMBIL SS-03b (DATA AKHIR REDO & UNDO) SAAT HASIL [3C] MUNCUL <<<]
-- Yang terlihat: JKT-002 = 2500000.00 (Redo bertahan), JKT-003 = 2500000.00 (Undo batal)
SELECT id_rekening, nama_nasabah, cabang, saldo, updated_at
FROM rekening_jakarta
ORDER BY id_rekening;


-- ----------------------------------------------------------------------------
-- SKENARIO 4: Distributed Recovery 2PC - Sisi Jakarta (SS-04)
-- Kasus: Transfer Rp 1.000.000 dari JKT-001 (Jakarta) ke BDG-001 (Bandung)
-- ----------------------------------------------------------------------------
-- [4-Pre] Cek & dokumentasikan SALDO JAKARTA SEBELUM 2PC (JKT-001 = 5100000.00)
-- [>>> 📸 AMBIL SS-04 (DATA AWAL JAKARTA) SEBELUM MENJALANKAN [4A]! <<<]
SELECT id_rekening, nama_nasabah, cabang, saldo, updated_at
FROM rekening_jakarta
ORDER BY id_rekening;

-- [4A] Fase Prepare di Jakarta (potong JKT-001 & simpan sebagai prepared transaction)
BEGIN;
UPDATE rekening_jakarta
SET saldo = saldo - 1000000, updated_at = NOW()
WHERE id_rekening = 'JKT-001';
PREPARE TRANSACTION 'tx_jkt_bdg_01';

-- [4B] Cek transaksi berstatus prepared (in-doubt) di Jakarta
SELECT gid, prepared, owner, database
FROM pg_prepared_xacts;

-- >>> SEKARANG PINDAH KE TAB 3 (node-bandung) UNTUK:
--     [4-Pre] SS data awal Bandung -> [4A] Prepare -> [4B] Cek -> SIGKILL & start -> [4C] SS in-doubt!

-- [4C] Setelah node-bandung hidup kembali & SS in-doubt di Tab 3 sudah diambil:
--      PENTING: BLOK & JALANKAN HANYA 1 BARIS INI SAJA! (Auto-Commit harus ON)
COMMIT PREPARED 'tx_jkt_bdg_01';

-- [4D] Verifikasi saldo akhir Jakarta setelah COMMIT PREPARED
-- [>>> 📸 AMBIL SS-04 (DATA AKHIR SISI JAKARTA: JKT-001 = 4100000.00) <<<]
SELECT id_rekening, nama_nasabah, cabang, saldo, updated_at
FROM rekening_jakarta
ORDER BY id_rekening;
