#!/usr/bin/env bash
# =====================================================================
# Cloud Agent start phase (runs on every boot).
#
#   - start the Docker daemon
#   - relax bridge netfilter so same-network containers can talk
#   - bring the full ETL / CDC stack up in the background
#
# This script is idempotent and returns once the stack has been started.
# =====================================================================
set -euo pipefail

REPO_ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
ETL_DIR="$REPO_ROOT/etl"

# ---------------------------------------------------------------------
# 1. Docker daemon
# ---------------------------------------------------------------------
sudo service docker start 2>/dev/null || true
for _ in $(seq 1 30); do
  if sudo docker info >/dev/null 2>&1; then break; fi
  sleep 1
done

# ---------------------------------------------------------------------
# 2. Bridge networking fix
#
# In this nested-container VM, routing bridged (same-network) container
# traffic through iptables/nftables drops the packets, so containers
# cannot reach each other by service name. Letting same-bridge traffic
# bypass netfilter restores container-to-container connectivity.
# ---------------------------------------------------------------------
sudo modprobe br_netfilter 2>/dev/null || true
sudo sysctl -w net.bridge.bridge-nf-call-iptables=0 >/dev/null 2>&1 || true
sudo sysctl -w net.bridge.bridge-nf-call-ip6tables=0 >/dev/null 2>&1 || true

# ---------------------------------------------------------------------
# 3. Permissions (cheap + idempotent; guards against fresh log dirs)
# ---------------------------------------------------------------------
mkdir -p "$ETL_DIR/airflow/logs" "$ETL_DIR/airflow/plugins"
sudo chown -R 50000:0 "$ETL_DIR/airflow/logs" "$ETL_DIR/airflow/plugins" "$ETL_DIR/dbt" 2>/dev/null || true
sudo chmod -R g+rwX "$ETL_DIR/airflow/logs" "$ETL_DIR/airflow/plugins" "$ETL_DIR/dbt" 2>/dev/null || true

# ---------------------------------------------------------------------
# 4. Bring the stack up
# ---------------------------------------------------------------------
[ -f "$ETL_DIR/.env" ] || cp "$ETL_DIR/.env.example" "$ETL_DIR/.env"
( cd "$ETL_DIR" && sudo docker compose up -d )

echo "[start] stack is up. Services:"
sudo docker ps --format '  {{.Names}}: {{.Status}}'
cat <<'EOF'

[start] Endpoints:
  - Airflow:        http://localhost:8080  (admin / admin)
  - ClickHouse:     http://localhost:8123  (airflow / airflow)
  - Metabase:       http://localhost:3000
  - Debezium REST:  http://localhost:8083
  - Kafka:          localhost:9092
  - Source Postgres:localhost:5432 (bank / bank, db bank_src)
EOF
