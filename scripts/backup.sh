#!/usr/bin/env bash
# Backup Personal AI Ringan: snapshot konsisten SQLite + session
# WhatsApp + workspace, diarsipkan bertanggal, rotasi 14 hari.
# Arsip berisi data pribadi user: salin keluar VPS terenkripsi.
set -euo pipefail

DATA_DIR="${DATA_DIR:-/var/lib/personal-ai}"
BACKUP_DIR="${BACKUP_DIR:-$DATA_DIR/backup}"
RETENSI_HARI="${RETENSI_HARI:-14}"
STAMP="$(date +%Y%m%d-%H%M%S)"
KERJA="$(mktemp -d)"
trap 'rm -rf "$KERJA"' EXIT

log() { printf '[backup] %s\n' "$*"; }
die() { printf '[backup] GAGAL: %s\n' "$*" >&2; exit 1; }

command -v sqlite3 >/dev/null || die "sqlite3 tidak ditemukan; pasang dulu (apt install sqlite3)"
mkdir -p "$BACKUP_DIR"

# Snapshot konsisten tiap database SQLite yang ada.
snapshot() {
  local sumber="$1" nama="$2"
  if [ -f "$sumber" ]; then
    sqlite3 "$sumber" ".backup '$KERJA/$nama'"
    log "snapshot $nama"
  else
    log "lewati $nama (tidak ditemukan: $sumber)"
  fi
}

snapshot "$DATA_DIR/new-api/new-api.db" "new-api.db"
snapshot "$DATA_DIR/zeroclaw/wa.db" "wa.db"
snapshot "$DATA_DIR/pengguna.db" "pengguna.db"

# Data non-database: memori agent dan workspace user.
for dir in zeroclaw workspace; do
  if [ -d "$DATA_DIR/$dir" ]; then
    cp -a "$DATA_DIR/$dir" "$KERJA/$dir"
    # File database sudah di-snapshot di atas; buang salinan mentahnya
    # agar arsip tidak berisi salinan tidak konsisten.
    find "$KERJA/$dir" -name '*.db' -delete
    find "$KERJA/$dir" -name '*.db-wal' -delete
    find "$KERJA/$dir" -name '*.db-shm' -delete
  fi
done

ARSIP="$BACKUP_DIR/personal-ai-$STAMP.tar.gz"
tar -czf "$ARSIP" -C "$KERJA" .
chmod 600 "$ARSIP"
log "arsip dibuat: $ARSIP ($(du -h "$ARSIP" | cut -f1))"

# Rotasi.
find "$BACKUP_DIR" -name 'personal-ai-*.tar.gz' -mtime +"$RETENSI_HARI" -delete
log "rotasi selesai (simpan $RETENSI_HARI hari)"
