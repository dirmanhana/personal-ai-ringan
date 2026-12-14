#!/usr/bin/env bash
# Tambah user Personal AI: buat workspace, catat pemetaan nomor,
# cetak potongan config allowlist ZeroClaw untuk ditambahkan manual.
#
# Pemakaian: ./scripts/tambah-user.sh +62812xxxxxxx "Nama User"
set -euo pipefail

DATA_DIR="${DATA_DIR:-/var/lib/personal-ai}"
WORKSPACE_DIR="$DATA_DIR/workspace"
MAP_DB="$DATA_DIR/pengguna.db"

die() { printf '[tambah-user] GAGAL: %s\n' "$*" >&2; exit 1; }

[ $# -eq 2 ] || die "pemakaian: $0 +62812xxxxxxx \"Nama User\""
NOMOR="$1"
NAMA="$2"

# Nomor format internasional, hanya + dan digit.
case "$NOMOR" in
  +[0-9]*) ;;
  *) die "nomor harus format internasional, contoh +62812xxxxxxx" ;;
esac
case "$NOMOR" in
  *[!+0-9]*) die "nomor hanya boleh berisi + dan digit" ;;
esac

command -v sqlite3 >/dev/null || die "sqlite3 tidak ditemukan; pasang dulu (apt install sqlite3)"

# Workspace per user, nama folder dari digit nomor.
DIGIT="${NOMOR#+}"
USER_DIR="$WORKSPACE_DIR/$DIGIT"
mkdir -p "$USER_DIR/catatan" "$USER_DIR/dokumen"
chmod 750 "$USER_DIR"

# Pemetaan user di SQLite operasional. Berisi data pribadi: 600.
sqlite3 "$MAP_DB" <<SQL
CREATE TABLE IF NOT EXISTS pengguna (
  nomor       TEXT PRIMARY KEY,
  nama        TEXT NOT NULL,
  workspace   TEXT NOT NULL,
  token_ref   TEXT,
  dibuat_pada TEXT NOT NULL DEFAULT (datetime('now'))
);
INSERT INTO pengguna (nomor, nama, workspace)
VALUES ('$NOMOR', '$(printf %s "$NAMA" | sed "s/'/''/g")', '$USER_DIR')
ON CONFLICT(nomor) DO UPDATE SET nama = excluded.nama;
SQL
chmod 600 "$MAP_DB"

cat <<PESAN
User tercatat: $NAMA ($NOMOR)
Workspace:     $USER_DIR

Langkah manual berikutnya:
  1. Tambahkan nomor ke external_peers di /var/lib/personal-ai/zeroclaw/config.toml:

       external_peers = [
         "$NOMOR",  # $NAMA
       ]

     (gabungkan dengan nomor yang sudah ada, jangan timpa)
  2. sudo systemctl restart zeroclaw
  3. Token/kuota user diatur di konsol New API.
PESAN
