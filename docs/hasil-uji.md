# Hasil uji lokal — 13 Desember 2026

Uji pasang gabungan New API + ZeroClaw di mesin lokal (x86_64 Linux),
tanpa pairing WhatsApp dan tanpa API key asli. Tujuannya mengganti
angka perkiraan di dokumen dengan angka terukur.

## Versi dan aset yang diuji

| Komponen | Versi | Aset rilis resmi | Ukuran binary |
|---|---|---|---|
| ZeroClaw | v0.9.0 | `zeroclaw-x86_64-unknown-linux-gnu.tar.gz` | 75 MB |
| New API | v1.0.0-rc.52 | `new-api-v1.0.0-rc.52` | 138 MB |

SHA256 kedua aset cocok dengan digest yang diterbitkan GitHub API
untuk rilis tersebut (nilai ada di `scripts/install.sh`).

## RAM idle terukur (RSS, setelah 3–10 detik jalan)

| Komponen | RAM idle |
|---|---|
| ZeroClaw (daemon, gateway 127.0.0.1, channel WA nonaktif) | ±49,5 MB |
| New API (SQLite, tanpa Redis) | ±74,6 MB |
| **Total** | **±124 MB** |

Catatan jujur: klaim proyek ZeroClaw "RAM di bawah 5 MB" tidak
terbukti pada rilis ini; angka nyatanya ±49,5 MB. Tetap ringan —
total ±124 MB nyaman di VPS 1 GB — tapi bukan sekelas binary mungil.
Batas systemd di repo (ZeroClaw 256 MB, New API 512 MB) masih longgar
dan aman.

## Yang terverifikasi

- **WhatsApp Web sudah termasuk rilis resmi** ZeroClaw v0.9.0.
  Dengan `session_path` terisi dan channel diaktifkan, task
  `whatsapp_web` jalan, file session dibuat, dan proses pairing
  dimulai. Tidak perlu build dari source. (Pairing beneran dengan
  nomor layanan belum dilakukan; itu langkah di VPS.)
  Peringatan kecil: `zeroclaw channel list` menampilkan baris
  membingungkan "WhatsApp (configured, not compiled)" di samping
  "✅ WhatsApp Web" — yang tidak ter-compile adalah mode Cloud API,
  mode Web yang kita pakai jalan.
- **Skema config provider/agent** dari `zeroclaw config schema`
  v0.9.0: provider di `[providers.models.custom.<alias>]` dengan
  `uri` = URL endpoint **penuh** (untuk New API:
  `http://127.0.0.1:3000/v1/chat/completions`), `api_key`, `model`,
  `wire_api = "chat_completions"`. Agent di `[agents.<alias>]` dengan
  `channels`, `model_provider = "custom.<alias>"`, dan wajib
  `risk_profile` + `runtime_profile` merujuk entri yang ada.
  Contoh config di repo sudah diperbarui sesuai ini dan diterima
  binary tanpa error validasi.
- **CLI daemon**: `zeroclaw --config-dir <dir> daemon --host
  127.0.0.1 -p <port>`. Config-dir berisi `config.toml` sekaligus
  state yang ditulis runtime (`data/`, `state/`, `agents/`), jadi
  tempatnya di direktori data, bukan `/etc`. Unit systemd sudah
  diperbaiki.
- **New API SQLite jalan tanpa Redis**, siap ±2,9 detik, konsol
  menjawab di `/api/status`.
- **New API bind ke semua antarmuka** (`*:3000`), tidak ada opsi
  bind localhost. Dokumen lama yang bilang "hanya localhost" salah;
  port 3000 wajib ditutup firewall, admin lewat SSH tunnel.

## Yang belum terverifikasi

- Pairing WhatsApp dengan nomor asli dan balas DM ujung-ke-ujung.
- Isolasi memori ZeroClaw per nomor user (satu agent untuk semua
  peer — apakah memori tercampur antar-user?).
- Pemetaan token/kuota New API per user (tahap 1 masih satu token
  pool untuk agent).
- Perilaku di bawah beban banyak user bersamaan.
