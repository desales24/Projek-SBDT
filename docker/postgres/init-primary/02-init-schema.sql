-- Inisialisasi Tabel Uji Cabang Jakarta (Node Primary -> Tereplikasi ke Replica)
CREATE TABLE IF NOT EXISTS rekening_jakarta (
    id_rekening VARCHAR(10) PRIMARY KEY,
    nama_nasabah VARCHAR(100) NOT NULL,
    cabang VARCHAR(30) NOT NULL DEFAULT 'Jakarta',
    saldo NUMERIC(15, 2) NOT NULL CHECK (saldo >= 0),
    updated_at TIMESTAMPTZ NOT NULL DEFAULT NOW()
);

INSERT INTO rekening_jakarta (id_rekening, nama_nasabah, cabang, saldo) VALUES
    ('JKT-001', 'Andi Pratama', 'Jakarta', 5000000.00),
    ('JKT-002', 'Budi Santoso', 'Jakarta', 3000000.00),
    ('JKT-003', 'Citra Dewi', 'Jakarta', 2500000.00)
ON CONFLICT (id_rekening) DO NOTHING;
