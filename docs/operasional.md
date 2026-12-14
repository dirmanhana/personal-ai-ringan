# Operasional

Semua perintah diasumsikan di VPS Debian/Ubuntu, repo ini di
`/opt/personal-ai/repo` (sesuaikan), layanan berjalan sebagai user
sistem `personalai`, data di `/var/lib/personal-ai`.

## Pasang pertama kali

1. Jalankan installer (membuat user sistem, direktori, unit systemd):

   ```bash
   sudo ./scripts/install.sh
   ```

   Installer mengunduh binary New API dan ZeroClaw dari rilis resmi
   GitHub masing-masing. URL dan versi diatur di variabel atas
   `scripts/install.sh`; verifikasi nama aset rilis terbaru sebelum
   menjalankan, dan cocokkan checksum bila diterbitkan.

   Rilis resmi ZeroClaw v0.9.0 sudah menyertakan WhatsApp Web
   (terverifikasi uji lokal, [hasil-uji.md](hasil-uji.md)); tidak
   perlu build dari source. Asetnya tar.gz — ekstrak binary
   `zeroclaw` dari dalamnya.

2. Isi config dari contohnya:

   ```bash
   sudo cp config/new-api.env.example /etc/personal-ai/new-api.env
   sudo cp config/zeroclaw.toml.example /var/lib/personal-ai/zeroclaw/config.toml
   sudo chmod 600 /etc/personal-ai/new-api.env /var/lib/personal-ai/zeroclaw/config.toml
   sudo chown personalai:personalai /var/lib/personal-ai/zeroclaw/config.toml
   ```

   Ganti `SESSION_SECRET` dengan acak panjang
   (`openssl rand -hex 32`) dan jangan pernah mengubahnya setelah
   layanan jalan (sesi login admin akan invalid).

3. Nyalakan New API, buat admin lewat konsol (SSH tunnel):

   ```bash
   sudo systemctl enable --now new-api
   ssh -L 3000:127.0.0.1:3000 user@vps   # dari laptop
   # buka http://localhost:3000, selesaikan setup wizard admin
   ```

   Binary New API bind ke semua antarmuka, jadi tutup port 3000 dari
   internet sebelum/sesudah langkah ini (SSH tunnel tetap jalan
   karena lewat localhost):

   ```bash
   sudo ufw deny 3000/tcp
   ```

4. Tambahkan channel upstream: satu channel per akun tim. Beri
   prioritas sama dan bobot sama agar trafik terbagi rata. Jalankan
   tes channel satu per satu. Atur harga/rasio model dan kuota awal.

5. Buat token untuk agent di konsol New API, masukkan ke config
   ZeroClaw sebagai `api_key` provider `custom.newapi` (uri endpoint
   penuh `http://127.0.0.1:3000/v1/chat/completions`, lihat
   `config/zeroclaw.toml.example`).

6. Nyalakan ZeroClaw dan pairing WhatsApp:

   ```bash
   sudo systemctl enable --now zeroclaw
   sudo journalctl -u zeroclaw -f   # QR / pair-code muncul di log
   ```

   Pindai dengan nomor WhatsApp khusus layanan. Session tersimpan di
   `session_path`; jangan hapus file itu kecuali memang mau pairing
   ulang.

7. Verifikasi ujung ke ujung: kirim DM dari nomor yang sudah masuk
   allowlist, pastikan dibalas; kirim dari nomor tak terdaftar,
   pastikan diabaikan. Jalankan `./scripts/cek-sehat.sh`.

## Tambah user

```bash
./scripts/tambah-user.sh +62812xxxxxxx "Nama User"
```

Skrip membuat workspace user, mencatat pemetaan nomor ↔ user di
SQLite operasional, dan mencetak potongan config peer group yang
harus ditambahkan ke `external_peers` di config ZeroClaw. Setelah
config diubah: `sudo systemctl restart zeroclaw`.

Token dan kuota user dibuat di konsol New API (tahap 1 memakai token
pool bersama; pemetaan token per user menyusul tahap 2 di
[arsitektur.md](arsitektur.md)).

## Tambah / ganti channel upstream

Di konsol New API: Channels → Add Channel, isi key akun upstream,
daftar model, grup yang sama dengan token agent, prioritas dan bobot.
Tes channel sebelum disimpan aktif. Channel yang kuotanya habis atau
akunnya bermasalah: nonaktifkan di konsol, trafik pindah sendiri ke
channel lain.

Saat kontrak batch penyedia datang: tambahkan key kontrak sebagai
channel prioritas tertinggi, pantau log beberapa hari, lalu turunkan
prioritas akun tim bertahap sampai bisa dilepas.

## Backup

```bash
./scripts/backup.sh
```

Membuat snapshot konsisten (`sqlite3 .backup`) database New API,
data ZeroClaw termasuk session WhatsApp, dan pemetaan user, lalu
mengarsipkannya bertanggal di direktori backup dengan rotasi 14 hari.
Salin arsip keluar VPS secara berkala dan terenkripsi; arsip berisi
data pribadi user dan session WhatsApp.

Jadwalkan harian lewat cron/systemd timer, misalnya 03:30.

## Pantau kesehatan

```bash
./scripts/cek-sehat.sh
sudo journalctl -u new-api -u zeroclaw --since today
```

Yang dipantau: kedua layanan aktif, konsol New API menjawab di
localhost, pemakaian RAM proses, sisa disk, dan di konsol New API:
channel yang sering gagal dan kuota token yang hampir habis.

## Masalah umum

- **Bot tidak membalas nomor tertentu.** Nomor belum ada di
  `external_peers`, atau formatnya beda (pakai format internasional
  `+62...`). Allowlist kosong menolak semua orang, itu memang
  default amannya.
- **Pairing WhatsApp lepas.** Cek log zeroclaw; session mungkin
  kedaluwarsa atau nomor dikeluarkan dari perangkat tertaut. Pairing
  ulang dari log. Jangan hapus `session_path` sembarangan.
- **Semua request model gagal.** Cek konsol New API: channel aktif?
  kuota token habis? akun upstream kena limit semua? Log pemakaian
  menunjukkan channel mana yang gagal dan kenapa.
- **RAM naik.** Cek proses mana (`cek-sehat.sh` menampilkannya).
  New API tanpa Redis seharusnya stabil; kalau log pemakaian sangat
  besar, pertimbangkan `LOG_SQL_DSN` terpisah atau rotasi log.
