# Personal AI Ringan

Personal AI multi-user yang sangat ringan untuk VPS kecil: satu nomor
WhatsApp melayani banyak user, tiap user punya akun dan kuotanya sendiri,
tugasnya ringan saja — mencatat, menyimpan dokumen, menyalin/transkrip,
dan chat harian.

Dua komponen, dua binary, tanpa runtime tambahan:

- **[ZeroClaw](https://github.com/zeroclaw-labs/zeroclaw)** (Rust) — agent
  dan channel WhatsApp. Satu nomor WhatsApp biasa dipasangkan lewat
  WhatsApp Web (pairing QR), pengirim digerbangi allowlist nomor.
- **[New API](https://github.com/QuantumNous/new-api)** (Go) — gateway
  pool API upstream. Akun upstream tim masuk sebagai channel, trafik
  dibagi rata antar-channel, channel yang kena limit/gagal otomatis
  pindah ke cadangan. Tiap user memegang token sendiri dengan kuota,
  jadi semua kebagian dan tidak ada yang bisa menguras pool sendirian.

Database semuanya **SQLite**: satu file per komponen, tanpa server
database terpisah, paling andal untuk skala ini dan paling ringan.
Jalur naik kelasnya jelas (PostgreSQL) kalau suatu hari memang perlu,
tanpa mengubah arsitektur.

## Arsitektur

```
User (WhatsApp) ──► satu nomor WA ──► ZeroClaw ──► New API ──► pool upstream
                                        agent        gateway     16 akun tim
                                        allowlist    channel     load balance
                                        memori       token+kuota failover
                                        SQLite       SQLite
```

Detail dan alasan tiap keputusan: [docs/arsitektur.md](docs/arsitektur.md).
Operasional harian (tambah user, tambah channel, backup):
[docs/operasional.md](docs/operasional.md). Angka RAM terukur dan
yang sudah/belum terverifikasi: [docs/hasil-uji.md](docs/hasil-uji.md).

## Prinsip

- **Minim resource.** Binary native + systemd, bukan Docker (compose
  disediakan sebagai alternatif). Target jalan nyaman di VPS 1–2 GB RAM.
- **Kode dan config rapih.** Semua config contoh di `config/`, unit
  systemd di `deploy/`, skrip operasional di `scripts/`. Tidak ada
  secret di repo: contoh memakai placeholder, nilai asli hanya di
  server (`.env` dan config lokal, keduanya di-gitignore).
- **Aman secara default.** Allowlist WhatsApp kosong berarti menolak
  semua orang; nomor user didaftarkan eksplisit. Konsol New API
  ditutup dari internet dengan firewall (binary-nya bind semua
  antarmuka); akses admin lewat SSH tunnel.
- **Siap naik kelas.** Nanti saat kontrak batch ke penyedia upstream
  datang, key kontrak masuk sebagai channel prioritas tertinggi dan
  akun tim diturunkan bertahap. User tidak merasakan perubahan.

## Tes lokal (clone, tanpa root/systemd)

Untuk mencoba MVP di mesin sendiri sebelum naik VPS:

```bash
git clone https://github.com/dirmanhana/personal-ai-ringan.git
cd personal-ai-ringan
mkdir -p bin data/new-api data/zeroclaw

# 1. Unduh binary rilis resmi (versi terverifikasi: docs/hasil-uji.md)
curl -L -o bin/new-api \
  https://github.com/QuantumNous/new-api/releases/download/v1.0.0-rc.52/new-api-v1.0.0-rc.52
curl -L https://github.com/zeroclaw-labs/zeroclaw/releases/download/v0.9.0/zeroclaw-x86_64-unknown-linux-gnu.tar.gz \
  | tar -xz -C bin
chmod +x bin/new-api bin/zeroclaw

# 2. New API (SQLite, tanpa server database). SESSION_SECRET buat
#    sekali dan simpan; jangan diganti-ganti.
PORT=3000 TZ=Asia/Jakarta SESSION_SECRET=$(openssl rand -hex 32) \
  SQLITE_PATH=$PWD/data/new-api/new-api.db ./bin/new-api
#    Buka http://localhost:3000 -> setup admin -> tambah channel
#    upstream (akunmu sendiri) -> buat token untuk agent.

# 3. ZeroClaw (terminal lain)
cp config/zeroclaw.toml.example data/zeroclaw/config.toml
#    Edit data/zeroclaw/config.toml:
#    - session_path: ganti ke path lokal, mis. data/zeroclaw/wa.db
#      (path absolut lebih aman)
#    - external_peers: isi nomormu sendiri untuk tes
#    - api_key: token dari New API; model: nama model di channel
./bin/zeroclaw --config-dir ./data/zeroclaw daemon --host 127.0.0.1 -p 19090
#    Pairing WhatsApp: QR / pair-code muncul di output, pindai dengan
#    nomor layanan. Lalu kirim DM dari nomor yang masuk allowlist.
```

`bin/` dan `data/` sudah di-gitignore, jadi binary, database, session
WhatsApp, dan config asli tidak akan ikut ter-commit.

## Mulai cepat (VPS Debian/Ubuntu)

```bash
sudo ./scripts/install.sh        # user sistem, direktori, unit systemd
# 1. isi config/new-api.env dari contohnya (SESSION_SECRET acak panjang)
# 2. salin config/zeroclaw.toml.example ke /var/lib/personal-ai/zeroclaw/config.toml, isi allowlist nomor user
sudo systemctl enable --now new-api zeroclaw
# 3. buka konsol New API lewat SSH tunnel, buat admin, tambah channel
#    upstream (satu channel per akun tim), buat token untuk agent
# 4. pairing WhatsApp: lihat log zeroclaw untuk QR / pair-code
./scripts/cek-sehat.sh
```

Langkah rinci dan verifikasi tiap tahap ada di
[docs/operasional.md](docs/operasional.md).

## Struktur repo

```
config/    contoh config (New API env, ZeroClaw TOML)
deploy/    unit systemd (utama) dan docker-compose (alternatif)
docs/      arsitektur dan operasional
scripts/   install, tambah user, backup, cek kesehatan
```

## Lisensi komponen

New API berlisensi AGPL-3.0; ZeroClaw MIT/Apache-2.0. Repo ini hanya
berisi config, skrip, dan dokumentasi deployment.
