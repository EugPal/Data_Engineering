#!/usr/bin/env bash
# =====================================================================
# Cloud Agent install phase.
#
# Durable, idempotent repository setup:
#   - install Docker Engine + Compose + fuse-overlayfs
#   - configure the Docker daemon for this nested-container VM
#   - materialize etl/.env from the template
#   - normalize bind-mount permissions for the Airflow (uid 50000) images
#   - pre-build / pre-pull all compose images so boots are fast
#
# Long-running services are NOT started here; that happens in start.sh.
# =====================================================================
set -euo pipefail

REPO_ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
ETL_DIR="$REPO_ROOT/etl"

echo "[install] repo root: $REPO_ROOT"

# ---------------------------------------------------------------------
# 1. Docker Engine + Compose plugin + fuse-overlayfs (idempotent)
# ---------------------------------------------------------------------
if ! command -v docker >/dev/null 2>&1; then
  echo "[install] installing Docker Engine..."
  sudo install -m 0755 -d /etc/apt/keyrings
  sudo apt-get update -y
  sudo apt-get install -y ca-certificates curl gnupg
  if [ ! -f /etc/apt/keyrings/docker.gpg ]; then
    curl -fsSL https://download.docker.com/linux/ubuntu/gpg \
      | sudo gpg --dearmor -o /etc/apt/keyrings/docker.gpg
    sudo chmod a+r /etc/apt/keyrings/docker.gpg
  fi
  echo "deb [arch=$(dpkg --print-architecture) signed-by=/etc/apt/keyrings/docker.gpg] https://download.docker.com/linux/ubuntu $(. /etc/os-release && echo "$VERSION_CODENAME") stable" \
    | sudo tee /etc/apt/sources.list.d/docker.list >/dev/null
  sudo apt-get update -y
  sudo apt-get install -y docker-ce docker-ce-cli containerd.io \
    docker-buildx-plugin docker-compose-plugin
else
  echo "[install] Docker already installed: $(docker --version)"
fi

# fuse-overlayfs handles container layer whiteouts in userspace, which the
# default containerd overlayfs snapshotter cannot do inside this nested VM.
if ! command -v fuse-overlayfs >/dev/null 2>&1; then
  sudo apt-get install -y fuse-overlayfs
fi

# Use the classic storage driver backed by fuse-overlayfs.
sudo mkdir -p /etc/docker
if [ ! -f /etc/docker/daemon.json ] || ! grep -q fuse-overlayfs /etc/docker/daemon.json; then
  echo '{
  "features": { "containerd-snapshotter": false },
  "storage-driver": "fuse-overlayfs"
}' | sudo tee /etc/docker/daemon.json >/dev/null
  sudo service docker restart 2>/dev/null || true
fi

# Make sure the invoking user can use docker without sudo in later shells.
sudo usermod -aG docker "$USER" 2>/dev/null || true

# ---------------------------------------------------------------------
# 2. Environment file (self-contained local source)
# ---------------------------------------------------------------------
if [ ! -f "$ETL_DIR/.env" ]; then
  echo "[install] creating etl/.env from template"
  cp "$ETL_DIR/.env.example" "$ETL_DIR/.env"
fi

# ---------------------------------------------------------------------
# 3. Bind-mount permissions for the Airflow image (runs as uid 50000)
# ---------------------------------------------------------------------
mkdir -p "$ETL_DIR/airflow/logs" "$ETL_DIR/airflow/plugins"
sudo chown -R 50000:0 "$ETL_DIR/airflow/logs" "$ETL_DIR/airflow/plugins" "$ETL_DIR/dbt"
sudo chmod -R g+rwX "$ETL_DIR/airflow/logs" "$ETL_DIR/airflow/plugins" "$ETL_DIR/dbt"

# ---------------------------------------------------------------------
# 4. Pre-build / pre-pull images so the first boot is fast
# ---------------------------------------------------------------------
sudo service docker start 2>/dev/null || true
sleep 3
echo "[install] building/pulling compose images (this can take a while)..."
( cd "$ETL_DIR" && sudo docker compose build )
( cd "$ETL_DIR" && sudo docker compose pull --ignore-buildable ) || true

echo "[install] done."
