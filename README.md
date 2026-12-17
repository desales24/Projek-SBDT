# Panduan Praktikum SBDT Kelompok 10 — Distributed Recovery & Fault Tolerance

Panduan ini berisi langkah praktikum berurutan dari awal (**Docker & login pgAdmin 4**) sampai **kriteria praktikum selesai**, lengkap dengan:

- **Sintaks SQL siap *copy–paste*** (1 blok = 1 hasil tabel utuh di **Data Output** pgAdmin).
- **Penanda Screenshot `Sebelum` & `Sesudah`** tepat di momen sebelum data diubah, agar bukti data awal dan data akhir selalu lengkap tanpa perlu mengulang lab.

---

## Ringkasan Lingkungan Lab

| Node / Service           | Peran                                                                                                    | Port Host | Database & Tabel Awal                                                                             |
| :----------------------- | :------------------------------------------------------------------------------------------------------- | :-------- | :------------------------------------------------------------------------------------------------ |
| `node-jakarta-primary` | Primary Cabang Jakarta (`wal_level=replica`, `max_prepared_transactions=10`, `log_checkpoints=on`) | `5432`  | `sbdt_bank` → `rekening_jakarta` (`JKT-001`: 5 jt, `JKT-002`: 3 jt, `JKT-003`: 2,5 jt) |
| `node-jakarta-replica` | Standby Streaming Replica Jakarta (`hot_standby=on`, slot `jakarta_replica_slot`)                    | `5433`  | `sbdt_bank` → replika *read-only* dari `node-jakarta-primary`                              |
| `node-bandung`         | Node Cabang Bandung (Partisipan 2PC)                                                                     | `5434`  | `sbdt_bank` → `rekening_bandung` (`BDG-001`: 2 jt, `BDG-002`: 1,5 jt, `BDG-003`: 4 jt) |
| `pgadmin4`             | Antarmuka Web Manajemen (`dpage/pgadmin4:9.20`)                                                        | `5050`  | Auto-konfigurasi 3 server via `servers.json` & `.pgpass`                                      |

> **Catatan PostgreSQL 19 (vs acuan PG 16 di dokumen):**
>
> - Statistik checkpoint berada di view **`pg_stat_checkpointer`** dengan kolom **`num_requested`** (pengganti `checkpoints_req` pada `pg_stat_bgwriter`).
> - `PGDATA` berada di `/var/lib/postgresql/19/docker`.
> - Ketiga container DB memakai `restart: "no"` agar tidak hidup otomatis saat simulasi crash `SIGKILL` / `stop`.

---

## Tahap 1 — Menyalakan Cluster Docker

Jalankan di PowerShell pada folder proyek (`c:\Users\Desales\Perkuliahan\semester 7\sbdt\projek`):

```powershell
docker compose up -d --wait
docker compose ps
```

*(Jika ingin mereset saldo & replikasi ke kondisi awal yang bersih, jalankan `docker compose down -v` lalu `docker compose up -d --wait`.)*

---

## Tahap 2 — Login & Siapkan Tab Query Tool di pgAdmin 4

1. Buka **http://localhost:5050** di browser.
2. Login dengan kredensial:
   - **Email**: `kelompok10@sbdt.com`
   - **Password**: `admin`
3. Di sidebar kiri (**Object Explorer**), buka **Servers → Kelompok 10 - SBDT Lab**. Klik ketiga server untuk menghubungkan (*connect* — password otomatis terbaca dari `.pgpass`).
4. Buka **3 tab Query Tool** (klik kanan **Databases → `sbdt_bank` → Query Tool** pada setiap server):
   - **Tab 1**: `node-jakarta-primary (PG19 Primary)`
   - **Tab 2**: `node-jakarta-replica (PG19 Standby)`
   - **Tab 3**: `node-bandung (PG19 Branch)`
   - **Tab 1B *(opsional untuk Skenario 3)***: buka 1 tab Query Tool lagi pada `node-jakarta-primary`.
5. Pastikan menu **Auto commit?** (di panah kecil `▾` sebelah tombol Play `▶`/`▶a`) sudah tercentang **ON** (bawaan pgAdmin 9.20).

> **Penting tentang Data Output pgAdmin:** Setiap kali menekan `F5`, tab **Data Output** di pgAdmin hanya menampilkan hasil `SELECT` terakhir. Karena itu semua query di bawah sudah disusun agar 1 blok menghasilkan 1 tabel utuh—dan **selalu ambil screenshot `SEBELUM` lebih dulu saat diminta**, sebelum lanjut ke perintah berikutnya yang menimpa layar output atau mengubah data!

---

## Tahap 3 — Skenario 1: Cluster & Replikasi (PJ: Orang 5 • Slide 10)

### 1. Jalankan di **Tab 1 (`node-jakarta-primary`)**

**Langkah `[1A]` — Cek versi & parameter kunci dalam 1 tabel:**

```sql
SELECT
    version(),
    current_setting('wal_level') AS wal_level,
    current_setting('max_prepared_transactions') AS max_prepared_transactions,
    current_setting('log_checkpoints') AS log_checkpoints;
```

**Langkah `[1B]` — Cek status replikasi aktif:**

```sql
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
```

> **📸 AMBIL `SS-01` (Slide 10 • Orang 5)** — **ambil sekarang tepat setelah `[1B]` muncul:**
>
> - Screenshot terminal `docker compose ps` (3 node + pgAdmin aktif/`healthy`) dan hasil `[1B]` `pg_stat_replication` yang menunjukkan **`state = streaming`**, **`sent_lsn`**, serta **`replay_lsn`**.

**Langkah `[1C]` — Pastikan Primary (`is_standby = f`) & cek saldo awal Jakarta:**

```sql
SELECT
    pg_is_in_recovery() AS is_standby,
    id_rekening,
    nama_nasabah,
    cabang,
    saldo,
    updated_at
FROM rekening_jakarta
ORDER BY id_rekening;
```

### 2. Jalankan di **Tab 2 (`node-jakarta-replica`)**

**Pastikan status Standby (`is_standby = t`) & data sudah tereplikasi:**

```sql
SELECT
    pg_is_in_recovery() AS is_standby,
    id_rekening,
    nama_nasabah,
    cabang,
    saldo,
    updated_at
FROM rekening_jakarta
ORDER BY id_rekening;
```

### 3. Jalankan di **Tab 3 (`node-bandung`)**

**Cek parameter kunci Bandung:**

```sql
SELECT
    current_setting('wal_level') AS wal_level,
    current_setting('max_prepared_transactions') AS max_prepared_transactions,
    current_setting('log_checkpoints') AS log_checkpoints;
```

---

## Tahap 4 — Skenario 2: Logging (WAL LSN) & Checkpoint — Sebelum vs Sesudah (PJ: Orang 5 • Slide 10)

Semua query tahap ini dijalankan di **Tab 1 (`node-jakarta-primary`)**.

**Langkah `[2A]` — Cek LSN & statistik checkpoint SEBELUM transaksi:**

```sql
SELECT
    pg_current_wal_lsn() AS lsn_sebelum,
    num_timed,
    num_requested,
    num_done,
    buffers_written
FROM pg_stat_checkpointer;
```

> **📸 AMBIL `SS-02 (SEBELUM)` SEKARANG — sebelum lanjut ke `[2B]`!**
>
> - Jangan timpa dulu layar Data Output ini! Catat/screenshot nilai `lsn_sebelum` dan `num_requested` awal sebelum diubah.

**Langkah `[2B]` — Setor Rp 100.000 ke `JKT-001`:**

```sql
UPDATE rekening_jakarta
SET saldo = saldo + 100000, updated_at = NOW()
WHERE id_rekening = 'JKT-001';
```

**Langkah `[2C]` — Pemicu Checkpoint manual *(jalankan 1 baris ini saja)*:**

```sql
CHECKPOINT;
```

**Langkah `[2D]` — Cek LSN & kenaikan `num_requested` SESUDAH transaksi + `CHECKPOINT;`:**

```sql
SELECT
    pg_current_wal_lsn() AS lsn_sesudah,
    num_timed,
    num_requested,
    num_done,
    buffers_written
FROM pg_stat_checkpointer;
```

> **📸 AMBIL `SS-02 (SESUDAH)` SEKARANG!**
>
> - Bandingkan dengan `SS-02 (SEBELUM)`: **`lsn_sesudah` bergeser maju** dan **`num_requested` bertambah +1** (setara `checkpoints_req` pada PG 16).

*(Opsional)* Jalankan di **Tab 2 (`node-jakarta-replica`)** untuk memastikan `JKT-001` ikut berubah menjadi `5100000.00`:

```sql
SELECT id_rekening, nama_nasabah, saldo FROM rekening_jakarta ORDER BY id_rekening;
```

---

## Tahap 5 — Skenario 3: Local Crash Recovery via `SIGKILL` — Data Awal, Crash, & Data Akhir (PJ: Orang 5 • Slide 11)

### 1. Ambil Data Awal SEBELUM crash di **Tab 1 (`node-jakarta-primary`)**

**Langkah `[3-Pre]` — Lihat saldo sebelum Skenario 3 (`JKT-002 = 3000000.00`, `JKT-003 = 2500000.00`):**

```sql
SELECT id_rekening, nama_nasabah, cabang, saldo, updated_at
FROM rekening_jakarta
ORDER BY id_rekening;
```

> **📸 AMBIL `SS-03 (DATA AWAL SEBELUM CRASH)` SEKARANG — sebelum menjalankan `[3A]` & `[3B]`!**
>
> - Bukti ini menunjukkan kondisi asli sebelum `JKT-002` (committed) dan `JKT-003` (uncommitted) diubah.

### 2. Jalankan transaksi *committed* & *uncommitted* di **Tab 1 (`node-jakarta-primary`)**

**Langkah `[3A]` — Transaksi *committed* (potong `JKT-002` Rp 500.000 lalu `COMMIT`):**

```sql
BEGIN;
UPDATE rekening_jakarta
SET saldo = saldo - 500000, updated_at = NOW()
WHERE id_rekening = 'JKT-002';
COMMIT;
```

**Langkah `[3B]` — Transaksi *uncommitted* (potong `JKT-003` Rp 500.000 TANPA `COMMIT`):**

```sql
BEGIN;
UPDATE rekening_jakarta
SET saldo = saldo - 500000, updated_at = NOW()
WHERE id_rekening = 'JKT-003';
```

*(Opsional tapi sangat bagus untuk pembuktian)* Di **Tab 1B (`node-jakarta-primary`)**, cek & screenshot transaksi menggantung (`idle in transaction`) **sebelum `SIGKILL`**:

```sql
SELECT
    pid,
    usename,
    application_name,
    state,
    xact_start,
    LEFT(query, 80) AS last_query
FROM pg_stat_activity
WHERE datname = 'sbdt_bank'
  AND pid <> pg_backend_pid()
ORDER BY xact_start NULLS LAST;
```

### 3. Matikan paksa & nyalakan ulang lewat **PowerShell Terminal**

```powershell
docker kill -s SIGKILL node-jakarta-primary
docker start node-jakarta-primary
Start-Sleep -Seconds 3
docker logs node-jakarta-primary --tail 25
```

> **📸 AMBIL `SS-03a` (Slide 11 • Orang 5)** — **tepat saat output `docker logs` muncul:**
>
> - Screenshot terminal berlatar gelap yang menampilkan log pemulihan otomatis pasca-`SIGKILL`: `database system was interrupted`, `automatic recovery in progress`, dan `redo starts at ...`.

### 4. Cek hasil Redo & Undo (Data Akhir) di **Tab 1 (`node-jakarta-primary`)**

Paste dan tekan **`F5`** (tekan sekali lagi jika diminta *reconnect*):

```sql
SELECT id_rekening, nama_nasabah, cabang, saldo, updated_at
FROM rekening_jakarta
ORDER BY id_rekening;
```

> **📸 AMBIL `SS-03b (DATA AKHIR)` (Slide 11 • Orang 5)** — **tepat saat tabel muncul:**
>
> - Bandingkan dengan `SS-03 (DATA AWAL)`: **`JKT-002` menjadi `2500000.00`** (Redo berhasil) dan **`JKT-003` tetap `2500000.00`** (Undo otomatis membatalkan transaksi menggantung).

---

## Tahap 6 — Skenario 4: Distributed Recovery 2PC — Data Awal, In-Doubt, & Data Akhir (PJ: Orang 6 • Slide 12)

Skenario transfer Rp 1.000.000 dari `JKT-001` (Jakarta) ke `BDG-001` (Bandung).

### 1. Ambil Data Awal SEBELUM 2PC di kedua cabang

**Di Tab 1 (`node-jakarta-primary`) — Langkah `[4-Pre]` (`JKT-001 = 5100000.00`):**

```sql
SELECT id_rekening, nama_nasabah, cabang, saldo, updated_at
FROM rekening_jakarta
ORDER BY id_rekening;
```

**Di Tab 3 (`node-bandung`) — Langkah `[4-Pre]` (`BDG-001 = 2000000.00`):**

```sql
SELECT id_rekening, nama_nasabah, cabang, saldo, updated_at
FROM rekening_bandung
ORDER BY id_rekening;
```

> **📸 AMBIL `SS-04 (DATA AWAL JAKARTA & BANDUNG)` SEKARANG — sebelum menjalankan `PREPARE TRANSACTION`!**
>
> - Menunjukkan saldo awal `JKT-001 = 5100000.00` dan `BDG-001 = 2000000.00` sebelum transfer Rp 1.000.000.

### 2. Fase Prepare di **Tab 1 (`node-jakarta-primary`)**

**Langkah `[4A]` — Prepare sisi Jakarta:**

```sql
BEGIN;
UPDATE rekening_jakarta
SET saldo = saldo - 1000000, updated_at = NOW()
WHERE id_rekening = 'JKT-001';
PREPARE TRANSACTION 'tx_jkt_bdg_01';
```

**Langkah `[4B]` — Cek status *prepared* di Jakarta:**

```sql
SELECT gid, prepared, owner, database FROM pg_prepared_xacts;
```

### 3. Fase Prepare di **Tab 3 (`node-bandung`)**

**Langkah `[4A]` — Prepare sisi Bandung:**

```sql
BEGIN;
UPDATE rekening_bandung
SET saldo = saldo + 1000000, updated_at = NOW()
WHERE id_rekening = 'BDG-001';
PREPARE TRANSACTION 'tx_jkt_bdg_01';
```

**Langkah `[4B]` — Cek status *prepared* (*in-doubt*) di Bandung sebelum crash:**

```sql
SELECT gid, prepared, owner, database FROM pg_prepared_xacts;
```

### 4. Matikan paksa & nyalakan ulang `node-bandung` via **PowerShell Terminal**

```powershell
docker kill -s SIGKILL node-bandung
docker start node-bandung
Start-Sleep -Seconds 3
```

### 5. Cek persistensi *in-doubt* di **Tab 3 (`node-bandung`)**

Tekan **`F5`** (*reconnect*) untuk membuktikan `tx_jkt_bdg_01` masih tersimpan setelah crash:

```sql
SELECT gid, prepared, owner, database FROM pg_prepared_xacts;
```

> **📸 AMBIL `SS-04 (IN-DOUBT PERSISTEN)` SEKARANG — sebelum menjalankan `COMMIT PREPARED`!**
>
> - Screenshot bukti baris **`tx_jkt_bdg_01` tetap bertahan** di `pg_prepared_xacts` pada `node-bandung` pasca-`SIGKILL` & restart (jika sudah di-commit, baris ini akan hilang!).

### 6. Selesaikan transaksi kedua node (`COMMIT PREPARED`)

> **PENTING:** Untuk `COMMIT PREPARED`, paste dan jalankan **HANYA 1 BARIS INI SAJA** (jangan digabung dengan `SELECT`, dan pastikan Auto-Commit ON).

**Di Tab 1 (`node-jakarta-primary`) — Langkah `[4C]` (1 baris saja):**

```sql
COMMIT PREPARED 'tx_jkt_bdg_01';
```

**Langkah `[4D]` — Cek saldo akhir Jakarta:**

```sql
SELECT id_rekening, nama_nasabah, cabang, saldo, updated_at
FROM rekening_jakarta
ORDER BY id_rekening;
```

**Di Tab 3 (`node-bandung`) — Langkah `[4D]` (1 baris saja):**

```sql
COMMIT PREPARED 'tx_jkt_bdg_01';
```

**Langkah `[4E-1]` — Pastikan `pg_prepared_xacts` di Bandung sudah kosong:**

```sql
SELECT gid, prepared, owner, database FROM pg_prepared_xacts;
```

**Langkah `[4E-2]` — Cek saldo akhir Bandung:**

```sql
SELECT id_rekening, nama_nasabah, cabang, saldo, updated_at
FROM rekening_bandung
ORDER BY id_rekening;
```

> **📸 AMBIL `SS-04 (DATA AKHIR SESUDAH COMMIT PREPARED)` (Slide 12 • Orang 6):**
>
> - Screenshot sukses `COMMIT PREPARED`, `pg_prepared_xacts` kosong, dan saldo akhir konsisten (**`JKT-001` = `4100000.00`**, **`BDG-001` = `3000000.00`**).

---

## Tahap 7 — Skenario 5: Fault Tolerance & Failover — Sebelum vs Sesudah Promosi (PJ: Orang 6 • Slide 13)

> **PERINGATAN URUTAN:** Jalankan tahap ini **hanya setelah Skenario 1–4 selesai**, karena promosi akan mengubah `node-jakarta-replica` menjadi Primary permanen.

### 1. Matikan `node-jakarta-primary` lewat **PowerShell Terminal**

```powershell
docker stop node-jakarta-primary
```

### 2. Uji penolakan tulis SEBELUM promosi di **Tab 2 (`node-jakarta-replica`)**

**Langkah `[5A]` — Pastikan masih berstatus Standby (`is_standby = t`):**

```sql
SELECT pg_is_in_recovery() AS is_standby;
```

**Langkah `[5B]` — Uji `INSERT` (harus ditolak karena *read-only*):**

```sql
INSERT INTO rekening_jakarta (id_rekening, nama_nasabah, saldo)
VALUES ('JKT-004', 'Gita Lestari', 1800000.00);
```

> **📸 AMBIL `SS-05a (SEBELUM PROMOSI)` SEKARANG — sebelum menjalankan `[5C]`!**
>
> - Screenshot pesan `ERROR: cannot execute INSERT in a read-only transaction` pada `node-jakarta-replica`. *(Jika sudah telanjur dipromosikan, error ini tidak bisa muncul lagi tanpa reset Docker.)*

### 3. Promosikan Replika menjadi Primary baru

- **Pilihan A — Langsung di Tab 2 pgAdmin (`[5C]`):**

```sql
SELECT pg_promote() AS promoted;
```

- **Pilihan B — Lewat Terminal *(jika ingin screenshot perintah persis `pg_ctl promote`)*:**

```powershell
docker exec -u postgres node-jakarta-replica pg_ctl promote -D /var/lib/postgresql/19/docker
```

### 4. Verifikasi tulis data sukses SESUDAH promosi di **Tab 2 (`node-jakarta-replica`)**

**Langkah `[5D]` — Pastikan status berubah menjadi Primary (`is_standby = f`):**

```sql
SELECT pg_is_in_recovery() AS is_standby;
```

**Langkah `[5E]` — Tambah nasabah baru `JKT-004` & cek tabel akhir:**

```sql
INSERT INTO rekening_jakarta (id_rekening, nama_nasabah, saldo)
VALUES ('JKT-004', 'Gita Lestari', 1800000.00);

SELECT id_rekening, nama_nasabah, cabang, saldo, updated_at
FROM rekening_jakarta
ORDER BY id_rekening;
```

> **📸 AMBIL `SS-05b (SESUDAH PROMOSI)` (Slide 13 • Orang 6):**
>
> - Screenshot promosi berhasil (`promoted = t` atau `server promoted`), `is_standby = f`, dan **`JKT-004` (`Gita Lestari`, `1800000.00`)** tampil sukses di tabel akhir (4 baris).

---

## Tahap 8 — Kriteria Praktikum Selesai (Definition of Done)

### Checklist Bukti Screenshot Lengkap (Audit Folder `dokumentasi/`)

- [X] **`SS-01`** (Slide 10 • Orang 5): 3 container aktif (`healthy`) & `pg_stat_replication` berstatus `streaming`.
  - *Bukti:* `dokumentasi/SS-01_1-cluster-docker-ps.png` & `dokumentasi/SS-01_2-replikasi-streaming.png`. *(Catatan: `dokumentasi/_arsip-docker-ps-lama.png` adalah screenshot lama yang dapat dihapus; opsional pelengkap Slide 10 atas `[1A]` parameter belum difoto.)*
- [X] **`SS-02 (Sebelum & Sesudah)`** (Slide 10 • Orang 5): Pergeseran `pg_current_wal_lsn()` & naiknya `num_requested` di `pg_stat_checkpointer` pasca-`CHECKPOINT;`.
  - *Bukti:* `dokumentasi/SS-02_1-sebelum-wal-checkpoint.png` (`lsn_sebelum = 0/0304F258`, `num_requested = 2`) → `dokumentasi/SS-02_2-sesudah-wal-checkpoint.png` (`lsn_sesudah = 0/0304F628`, `num_requested = 3`).
- [X] **`SS-03 (Awal)`, `SS-03a`, & `SS-03b`** (Slide 11 • Orang 5): Saldo sebelum crash, log pemulihan otomatis pasca-`SIGKILL`, serta saldo akhir bukti Redo (`JKT-002 = 2500000.00`) & Undo (`JKT-003 = 2500000.00`).
  - *Bukti:* `dokumentasi/SS-03_0-data-awal-sebelum-crash.png`, `dokumentasi/SS-03a-log-crash-recovery-sigkill.png`, dan `dokumentasi/SS-03b-data-akhir-redo-undo.png`. *(Catatan opsional: screenshot sesi `idle in transaction` di Tab 1B tidak wajib, namun boleh ditambahkan jika ingin bukti kondisi menggantung sebelum `SIGKILL`.)*
- [X] **`SS-04 (Awal, In-Doubt, & Akhir)`** (Slide 12 • Orang 6): Saldo sebelum 2PC, `tx_jkt_bdg_01` persisten di `pg_prepared_xacts` pasca-crash `node-bandung`, serta saldo konsisten setelah `COMMIT PREPARED` (`JKT-001 = 4100000.00`, `BDG-001 = 3000000.00`).
  - *Bukti:* `dokumentasi/SS-04_1-data-awal-jakarta.png`, `dokumentasi/SS-04_2-data-awal-bandung.png`, `dokumentasi/SS-04_3-in-doubt-pg-prepared-xacts-bandung.png`, `dokumentasi/SS-04_4-data-akhir-jakarta.png`, dan `dokumentasi/SS-04_5-data-akhir-bandung.png`. *(Catatan pelengkap: screenshot pesan sukses `COMMIT PREPARED` / `pg_prepared_xacts` kosong `[4E-1]` belum tersimpan terpisah.)*
- [X] **`SS-05a` (Sebelum Promosi)** (Slide 13 • Orang 6): Error *read-only* pada `node-jakarta-replica` saat primary mati.
  - *Bukti:* `dokumentasi/SS-05a-error-read-only-replica.png` (`ERROR: cannot execute INSERT in a read-only transaction`).
- [X] **`SS-05b` (Sesudah Promosi)** (Slide 13 • Orang 6): Status berubah menjadi Primary (`is_standby = false`) & tulis data baru `JKT-004` sukses.
  - *Bukti:* `dokumentasi/SS-05b_1-status-primary-is-standby-false.png` dan `dokumentasi/SS-05b_2-insert-sukses-setelah-promosi.png`. *(Catatan opsional: hasil eksekusi `[5C]` `SELECT pg_promote();` / CLI `pg_ctl promote` belum terfoto terpisah.)*

### Checklist Penyelesaian Presentasi Kelompok 10

- [X] Screenshot terminal memakai latar gelap, teks terbaca jelas, dan **diberi label `SS-01` s.d. `SS-05b`** *(seluruh file di `dokumentasi/` sudah diberi label standar `SS-01` s.d. `SS-05b`)*.
- [ ] Seluruh **14 slide** seragam (font & warna) dengan *speaker notes* per anggota *(Blok Praktikum **Slide 10–13** beserta speaker notes sudah selesai di `ppt/Presentasi Praktikum - Kelompok 10 (SBDT).pptx`; tinggal menggabungkan **Slide 1–9** Blok Teori & **Slide 14** Penutup)*.
- [ ] File konfigurasi Docker, bukti gambar, dan **slide final** tersimpan dalam satu folder repositori kelompok *(konfigurasi, bukti gambar, dan slide praktikum `Slide 10–13` sudah tersimpan; tinggal penggabungan final)*.
- [ ] Keenam anggota memahami garis besar teori dan hasil praktikum sebelum presentasi.

---

## Reset Lab ke Kondisi Awal (Jika Ingin Mengulang)

```powershell
docker compose down -v
docker compose up -d --wait
```
