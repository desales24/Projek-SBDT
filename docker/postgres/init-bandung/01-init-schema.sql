-- Inisialisasi Tabel Uji Cabang Bandung (Partisipan Transaksi Lintas Cabang 2PC)
CREATE TABLE IF NOT EXISTS rekening_bandung (
    id_rekening VARCHAR(10) PRIMARY KEY,
    nama_nasabah VARCHAR(100) NOT NULL,
    cabang VARCHAR(30) NOT NULL DEFAULT 'Bandung',
    saldo NUMERIC(15, 2) NOT NULL CHECK (saldo >= 0),
    updated_at TIMESTAMPTZ NOT NULL DEFAULT NOW()
);

INSERT INTO rekening_bandung (id_rekening, nama_nasabah, cabang, saldo) VALUES
    ('BDG-001', 'Dina Permata', 'Bandung', 2000000.00),
    ('BDG-002', 'Eko Wijaya', 'Bandung', 1500000.00),
    ('BDG-003', 'Fajar Nugraha', 'Bandung', 4000000.00)
ON CONFLICT (id_rekening) DO NOTHING;
