-- ============================================================================
-- TAB 1B (OPSIONAL - SKENARIO 3): Buka di tab Query Tool BARU pada server:
--   "node-jakarta-primary (PG19 Primary)" | Database: sbdt_bank
-- Gunanya untuk mengecek dari dalam pgAdmin bahwa transaksi [3B] di Tab 1
-- sedang menggantung (idle in transaction) sebelum container di-SIGKILL.
-- ============================================================================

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
