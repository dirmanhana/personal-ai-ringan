# Arsitektur

## Tujuan

Personal AI untuk banyak user di VPS kecil. Tugasnya ringan: mencatat,
menyimpan dokumen, menyalin/transkrip, chat harian. Bukan agent otonom
penuh; permukaan tool sekecil mungkin.

Kebutuhan yang menentukan desain:

1. **Satu nomor WhatsApp** untuk semua user. Identitas user = nomor
   pengirim.
2. **Pool akun upstream** dari ±16 anggota tim, masing-masing akun
   sendiri, supaya semua user kebagian. Nanti diganti/ditambah kontrak
   batch langsung ke penyedia.
3. **Sangat ringan**: minim RAM, minim proses, minim dependensi.
4. **Kode dan config rapih**, gampang dirawat tim kecil.

## Komponen

### ZeroClaw — agent + WhatsApp

- Binary Rust tunggal (75 MB di disk, v0.9.0). RAM idle terukur
  ±49,5 MB pada uji lokal 13 Des 2026 — bukan di bawah 5 MB seperti
  klaim proyeknya. Lihat [hasil-uji.md](hasil-uji.md).
- WhatsApp Web mode: nomor biasa dipasangkan lewat QR/pair-code,
  tanpa akun Meta Business. Rilis resmi v0.9.0 sudah menyertakannya
  (terverifikasi: task `whatsapp_web` jalan dan session dibuat);
  `session_path` harus persisten, menghapusnya memaksa pairing ulang.
- Pengirim digerbangi **peer group**: `external_peers` berisi nomor
  user yang boleh bicara. Kosong = menolak semua. Ini gerbang utama;
  jangan pernah isi `"*"`.
- `dm_policy = "allowlist"`, `group_policy = "ignore"`: hanya DM dari
  nomor terdaftar yang diproses.
- Memori agent di SQLite.

Kenapa bukan Hermes: WhatsApp Hermes berjalan lewat bridge Node.js
(Baileys) di belakang Python, jadi ada dua runtime yang hidup.
ZeroClaw satu binary native.

### New API — gateway pool upstream

- Binary Go tunggal, konsol web bawaan.
- Tiap akun upstream tim = satu **channel**. Channel diberi prioritas
  dan bobot; trafik dibagi rata, channel kena rate limit/kuota habis/
  gagal otomatis pindah ke channel cadangan (retry + failover).
- Tiap user/token punya **kuota** dan batas model; pemakaian tercatat
  per token dan per channel, jadi adil antar-user dan antar-anggota
  tim (ketahuan akun siapa yang paling terpakai).
- Endpoint OpenAI-compatible di `http://127.0.0.1:3000/v1`; ZeroClaw
  menunjuk ke sini. Key upstream asli tidak pernah keluar dari gateway.
- Binary bind ke SEMUA antarmuka, tidak ada opsi bind localhost
  (terverifikasi uji lokal). Port konsol wajib ditutup firewall dari
  internet; admin masuk lewat SSH tunnel.

Alternatif yang dipertimbangkan: One API (aslinya New API, MIT, lebih
ramping, fitur user/kuota lebih sedikit) dan Bifrost (gateway Go
sangat cepat, virtual key + budget, tapi tanpa panel manajemen user).
New API dipilih karena manajemen user/kuota/billing sudah bawaan.

### Database: SQLite di semua lapis

- New API: SQLite bawaan saat `SQL_DSN` kosong; path file diatur
  `SQLITE_PATH`. Redis tidak dipakai (opsional, hanya untuk
  multi-instance).
- ZeroClaw: memori SQLite + file session WhatsApp.
- Pemetaan user (nomor WA ↔ token ↔ workspace): SQLite kecil milik
  skrip operasional.

Alasan: nol server database, nol RAM tambahan, backup cukup menyalin
file (dengan `sqlite3 .backup` agar konsisten), dan keandalannya
terbukti untuk beban tulis sebesar ini (chat harian, bukan transaksi
ribuan per detik). Naik ke PostgreSQL hanya kalau nanti multi-instance
atau beban tulisnya benar-benar menuntut; New API mendukungnya lewat
`SQL_DSN` tanpa ganti arsitektur.

## Aliran request

1. User mengirim DM WhatsApp ke nomor layanan.
2. ZeroClaw memeriksa nomor pengirim terhadap peer group. Tidak
   terdaftar → diabaikan.
3. Agent memproses pesan (catatan/dokumen/transkrip/chat) memakai
   memori dan workspace user tersebut.
4. Panggilan model pergi ke New API dengan token agent; New API
   memilih channel upstream berdasarkan prioritas/bobot, meneruskan,
   dan mencatat pemakaian terhadap kuota.
5. Channel gagal/kena limit → New API mencoba channel berikutnya;
   user hanya melihat satu jawaban berhasil.
6. Jawaban kembali ke user lewat WhatsApp.

## Isolasi antar-user

Yang sudah pasti dari desain:

- Gerbang nomor: hanya nomor terdaftar yang dilayani.
- Kuota per token di New API: satu user tidak bisa menguras pool.
- Workspace dokumen per user di disk, kuota disk per user.
- Tidak ada akses shell untuk user; tool agent dibatasi tugas ringan.

Yang **wajib diverifikasi saat uji pasang** (belum terbukti dari
dokumentasi):

- Apakah memori/sesi ZeroClaw terisolasi per peer WhatsApp, atau
  tercampur dalam satu agent.
- Apakah satu channel WhatsApp bisa melayani banyak agent (satu agent
  per user, masing-masing token New API sendiri), atau satu agent
  untuk semua peer.

Rencana bertahapnya:

- **Tahap 1 (sekarang):** satu agent ZeroClaw, satu token New API
  untuk pool, kuota global + allowlist nomor. Cukup untuk user awal.
- **Tahap 2:** kalau isolasi per peer terbukti, petakan tiap user ke
  token dan kuotanya sendiri. Kalau tidak terbukti, tambahkan router
  tipis di depan New API yang memetakan nomor pengirim → token user,
  atau pisahkan proses agent per kelompok user.
- **Tahap 3:** kontrak batch penyedia masuk sebagai channel
  prioritas tertinggi; akun tim diturunkan bertahap sampai lepas.

## Keamanan

- Secret hanya di server: `config/*.env` dan config lokal tidak masuk
  git (lihat `.gitignore`). Contoh config memakai placeholder.
- Konsol New API tidak terekspos internet: port 3000 ditutup
  firewall (binary bind semua antarmuka), admin lewat SSH tunnel.
- File pemetaan user dan database berisi data pribadi user: izin
  `600`, pemilik user sistem layanan, backup terenkripsi di luar VPS.
- Akun upstream harus akun yang memang hak tim untuk dipakai sesuai
  ketentuan penyedia. Pool akun personal untuk melayani banyak user
  adalah wilayah abu-abu; kontrak batch (tahap 3) adalah
  penyelesaiannya, jangan ditunda setelah volume membenarkan.
- Nomor WhatsApp layanan adalah titik tunggal: kalau nomor kena
  banned WhatsApp, semua user terdampak. Pakai nomor khusus layanan,
  bukan nomor pribadi, dan patuhi kebijakan WhatsApp (jangan spam,
  hanya balas user yang memulai chat).

## Perkiraan resource

Terukur pada uji lokal 13 Des 2026 ([hasil-uji.md](hasil-uji.md)):

| Komponen | RAM idle (RSS terukur) | Binary |
|---|---|---|
| ZeroClaw v0.9.0 | ±49,5 MB | 75 MB |
| New API v1.0.0-rc.52 | ±74,6 MB | 138 MB |
| SQLite (di dalam proses di atas) | — | — |
| Sistem operasi + systemd | 200–400 MB (perkiraan) | — |

Total kedua layanan ±124 MB idle.

VPS 1 GB RAM cukup untuk mulai; 2 GB lega untuk puluhan user ringan
karena beban model ada di upstream, bukan di VPS. Disk ditentukan
dokumen user; beri kuota per user sejak awal.
