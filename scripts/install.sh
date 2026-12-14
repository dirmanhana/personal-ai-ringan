#!/usr/bin/env bash
# Installer Personal AI Ringan untuk VPS Debian/Ubuntu.
# Membuat user sistem, direktori, mengunduh binary, memasang unit
# systemd. Tidak menyalakan layanan: config diisi dulu secara manual
# (lihat docs/operasional.md).
set -euo pipefail

# --- Sesuaikan sebelum menjalankan -------------------------------------
# URL aset rilis resmi. Verifikasi nama aset dan versi terbaru di:
#   https://github.com/QuantumNous/new-api/releases
#   https://github.com/zeroclaw-labs/zeroclaw/releases
# Rilis resmi ZeroClaw v0.9.0 sudah menyertakan WhatsApp Web
# (terverifikasi uji lokal 13 Des 2026, docs/hasil-uji.md), jadi
# tidak perlu build dari source. Aset tar.gz berisi binary
# `zeroclaw` di akar arsip; ekstrak dulu, atau letakkan binary-nya
# di $BIN_DIR/zeroclaw lalu jalankan dengan SKIP_DOWNLOAD=1.
# Versi terverifikasi uji lokal 13 Des 2026 (docs/hasil-uji.md).
NEW_API_URL="${NEW_API_URL:-https://github.com/QuantumNous/new-api/releases/download/v1.0.0-rc.52/new-api-v1.0.0-rc.52}"
NEW_API_SHA256="${NEW_API_SHA256:-3a9304ab86dae125fe2d55671b688464bd1fdd29dac4af295321f3ec6b687f9e}"
ZEROCLAW_URL="${ZEROCLAW_URL:-https://github.com/zeroclaw-labs/zeroclaw/releases/download/v0.9.0/zeroclaw-x86_64-unknown-linux-gnu.tar.gz}"
ZEROCLAW_SHA256="${ZEROCLAW_SHA256:-ce9cdfd3d419ff2ee668b0741d4cea41eaee9c637c6f590c3faf3e37b6507db9}"
# Aset ZeroClaw adalah tar.gz: installer mengekstrak binary `zeroclaw`
# dari dalamnya. Jangan pasang arsipnya langsung sebagai binary.
# Kalau URL diganti ke versi lain, kosongkan SHA256-nya juga
# (NEW_API_SHA256= ZEROCLAW_SHA256=) atau isi checksum versi baru.
SKIP_DOWNLOAD="${SKIP_DOWNLOAD:-0}"

APP_USER="personalai"
BIN_DIR="/opt/personal-ai/bin"
DATA_DIR="/var/lib/personal-ai"
CONF_DIR="/etc/personal-ai"
REPO_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"

log() { printf '[install] %s\n' "$*"; }
die() { printf '[install] GAGAL: %s\n' "$*" >&2; exit 1; }

[ "$(id -u)" -eq 0 ] || die "jalankan dengan sudo/root"

# --- User sistem dan direktori -----------------------------------------
if ! id "$APP_USER" >/dev/null 2>&1; then
  useradd --system --home-dir "$DATA_DIR" --shell /usr/sbin/nologin "$APP_USER"
  log "user sistem $APP_USER dibuat"
fi

install -d -o "$APP_USER" -g "$APP_USER" -m 750 \
  "$BIN_DIR" \
  "$DATA_DIR/new-api" \
  "$DATA_DIR/zeroclaw" \
  "$DATA_DIR/workspace" \
  "$DATA_DIR/backup"
install -d -o root -g "$APP_USER" -m 750 "$CONF_DIR"
log "direktori siap"

# --- Unduh binary --------------------------------------------------------
# Unduh ke file sementara dan verifikasi checksum bila diberikan.
# Pemanggil yang memasang hasilnya ke tujuan akhir.
unduh() {
  local url="$1" tujuan="$2" nama="$3" sha256="${4:-}"
  [ -n "$url" ] || die "URL $nama kosong; isi variabel di atas skrip ini atau pakai SKIP_DOWNLOAD=1"
  log "mengunduh $nama dari $url"
  curl -fL --retry 3 -o "$tujuan" "$url"
  if [ -n "$sha256" ]; then
    command -v sha256sum >/dev/null || die "sha256sum tidak ditemukan; pasang coreutils atau kosongkan checksum $nama"
    printf '%s  %s\n' "$sha256" "$tujuan" | sha256sum -c - >/dev/null \
      || die "checksum $nama tidak cocok; unduhan rusak atau versi berubah, berhenti"
    log "checksum $nama cocok"
  fi
}

pasang_binary() {
  local sumber="$1" tujuan="$2"
  install -o "$APP_USER" -g "$APP_USER" -m 750 "$sumber" "$tujuan.tmp"
  mv "$tujuan.tmp" "$tujuan"
}

if [ "$SKIP_DOWNLOAD" != "1" ]; then
  KERJA="$(mktemp -d)"
  trap 'rm -rf "$KERJA"' EXIT

  # New API: asetnya binary langsung.
  unduh "$NEW_API_URL" "$KERJA/new-api" "New API" "$NEW_API_SHA256"
  pasang_binary "$KERJA/new-api" "$BIN_DIR/new-api"

  # ZeroClaw: asetnya tar.gz, binary `zeroclaw` di akar arsip.
  unduh "$ZEROCLAW_URL" "$KERJA/zeroclaw.tar.gz" "ZeroClaw" "$ZEROCLAW_SHA256"
  mkdir -p "$KERJA/zeroclaw-isi"
  tar -xzf "$KERJA/zeroclaw.tar.gz" -C "$KERJA/zeroclaw-isi"
  [ -f "$KERJA/zeroclaw-isi/zeroclaw" ] \
    || die "binary zeroclaw tidak ada di akar arsip; periksa isi $ZEROCLAW_URL"
  pasang_binary "$KERJA/zeroclaw-isi/zeroclaw" "$BIN_DIR/zeroclaw"
  log "binary ZeroClaw diekstrak dari arsip dan terpasang"
else
  log "SKIP_DOWNLOAD=1, binary dianggap sudah ada di $BIN_DIR"
fi
[ -x "$BIN_DIR/new-api" ] || die "binary new-api tidak ditemukan di $BIN_DIR"
[ -x "$BIN_DIR/zeroclaw" ] || die "binary zeroclaw tidak ditemukan di $BIN_DIR"

# --- Unit systemd ---------------------------------------------------------
install -m 644 "$REPO_DIR/deploy/systemd/new-api.service" /etc/systemd/system/
install -m 644 "$REPO_DIR/deploy/systemd/zeroclaw.service" /etc/systemd/system/
systemctl daemon-reload
log "unit systemd terpasang (belum dinyalakan)"

cat <<'PESAN'

Langkah berikutnya (docs/operasional.md):
  1. sudo cp config/new-api.env.example /etc/personal-ai/new-api.env
     sudo cp config/zeroclaw.toml.example /var/lib/personal-ai/zeroclaw/config.toml
     sudo chmod 600 /etc/personal-ai/new-api.env /var/lib/personal-ai/zeroclaw/config.toml
     sudo chown personalai:personalai /var/lib/personal-ai/zeroclaw/config.toml
     Isi SESSION_SECRET dan allowlist nomor user.
  2. sudo systemctl enable --now new-api
     Buat admin + channel upstream + token lewat konsol (SSH tunnel).
  3. sudo systemctl enable --now zeroclaw
     Pairing WhatsApp dari QR/pair-code di journalctl -u zeroclaw.
PESAN
