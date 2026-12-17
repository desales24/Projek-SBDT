#!/usr/bin/env bash
set -Eeo pipefail

PRIMARY_HOST="${PRIMARY_HOST:-node-jakarta-primary}"
PRIMARY_PORT="${PRIMARY_PORT:-5432}"
REPLICATOR_USER="${REPLICATOR_USER:-replicator}"
REPLICATOR_PASSWORD="${REPLICATOR_PASSWORD:-replicator_pass}"
REPLICATION_SLOT="${REPLICATION_SLOT:-jakarta_replica_slot}"

# Jika data directory replika masih kosong, lakukan base backup dari Primary
if [ ! -s "$PGDATA/PG_VERSION" ]; then
    echo "[Replica Init] Data directory kosong ($PGDATA). Menunggu ${PRIMARY_HOST}:${PRIMARY_PORT} siap..."
    until pg_isready -h "$PRIMARY_HOST" -p "$PRIMARY_PORT" -U "${POSTGRES_USER:-postgres}" >/dev/null 2>&1; do
        sleep 2
    done

    mkdir -p "$PGDATA"
    rm -rf "${PGDATA:?}/"*
    chown -R postgres:postgres /var/lib/postgresql
    chmod 0700 "$PGDATA"

    echo "[Replica Init] Menjalankan pg_basebackup dari ${PRIMARY_HOST} (slot: ${REPLICATION_SLOT})..."
    until gosu postgres env PGPASSWORD="$REPLICATOR_PASSWORD" pg_basebackup \
        -h "$PRIMARY_HOST" \
        -p "$PRIMARY_PORT" \
        -U "$REPLICATOR_USER" \
        -D "$PGDATA" \
        -Fp -Xs -P -R \
        -S "$REPLICATION_SLOT"; do
        echo "[Replica Init] Menunggu slot/koneksi replikasi siap..."
        sleep 2
    done

    chown -R postgres:postgres "$PGDATA"
    chmod 0700 "$PGDATA"
    echo "[Replica Init] Base backup selesai (standby.signal & primary_conninfo terbuat)."
else
    echo "[Replica Init] Data directory sudah terinisialisasi ($PGDATA). Melanjutkan startup PostgreSQL..."
fi

exec /usr/local/bin/docker-entrypoint.sh "$@"
