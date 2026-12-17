#!/usr/bin/env bash
# Catatan: script di /docker-entrypoint-initdb.d dapat di-source oleh docker-entrypoint.sh
# saat mount dari Windows tidak memiliki bit executable (+x), sehingga tidak memakai `set -u`.

psql -v ON_ERROR_STOP=1 --username "$POSTGRES_USER" --dbname "$POSTGRES_DB" <<-EOSQL
    DO \$\$
    BEGIN
        IF NOT EXISTS (SELECT 1 FROM pg_roles WHERE rolname = '${REPLICATOR_USER}') THEN
            EXECUTE format('CREATE ROLE %I WITH REPLICATION LOGIN PASSWORD %L', '${REPLICATOR_USER}', '${REPLICATOR_PASSWORD}');
        END IF;
    END
    \$\$;

    SELECT pg_create_physical_replication_slot('jakarta_replica_slot')
    WHERE NOT EXISTS (
        SELECT 1 FROM pg_replication_slots WHERE slot_name = 'jakarta_replica_slot'
    );
EOSQL

# Izinkan koneksi streaming replication dari container replika
echo "host replication ${REPLICATOR_USER} 0.0.0.0/0 scram-sha-256" >> "$PGDATA/pg_hba.conf"
echo "host replication ${REPLICATOR_USER} ::/0 scram-sha-256" >> "$PGDATA/pg_hba.conf"
