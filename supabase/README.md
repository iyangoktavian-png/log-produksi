# BERKALA — Supabase dan privasi per tim

## Prinsip deployment

- Satu project Supabase milik pelanggan untuk setiap instansi/tim mandiri.
- Pemilik aplikasi BERKALA tidak ditambahkan sebagai anggota project pelanggan dan tidak memiliki kredensial untuk membaca data pelanggan.
- Untuk satu project yang menampung lebih dari satu tim, semua tabel laporan, profil, metadata foto, dan Storage menggunakan RLS berdasarkan `team_id`.
- Jangan pernah memasukkan `service_role` key ke browser, file konfigurasi publik, repository, atau APK. Kunci tersebut hanya disimpan sebagai secret Edge Function.

## Urutan pemasangan

Lihat panduan lengkap di [SETUP.md](SETUP.md). Jalankan pada project pelanggan:

1. `supabase/schema.sql`
2. `supabase/migrations/20261212_team_isolation.sql`
3. `supabase/migrations/20261213_offline_sync.sql`
4. `supabase/migrations/20261214_report_tombstones.sql`

Jika project sudah pernah menjalankan migrasi 20261213 versi lama, tetap jalankan migrasi 20261214 agar kolom penanda penghapusan tersedia.

Pemilik project membuat akun Auth pertama melalui Dashboard, membuat satu team, lalu menetapkan akun tersebut sebagai ADMIN menggunakan SQL bootstrap di `SETUP.md`. Setelah itu nonaktifkan public sign-up.

## Lima role resmi

- `ADMIN`: dapat membuat akun dengan salah satu dari lima role.
- `KA_SPPG`: hanya dapat membuat akun `ASLAP`.
- `ASLAP`: asisten lapangan.
- `AG`: ahli gizi.
- `AK`: akuntan.

Pemeriksaan role dilakukan di Edge Function, bukan hanya melalui tampilan. Pengguna biasa tidak dapat mengubah role, status aktif, atau `team_id` profil melalui browser.

## Login dan data offline

Aplikasi utama meminta URL Supabase dan anon/publishable key milik instansi saat pertama kali digunakan. Setelah login, database lokal IndexedDB dipisahkan berdasarkan project dan `team_id`. Laporan dan foto disimpan lokal terlebih dahulu, kemudian disinkronkan ke tabel `production_reports` dan bucket Storage privat `berkala-private` ketika online. Penghapusan laporan disinkronkan menggunakan `deleted_at` agar laporan yang dihapus tidak muncul kembali di perangkat lain.

## Pengujian otomatis

GitHub Actions menjalankan:
- pemeriksaan sintaks JavaScript dan build APK Android;
- verifikasi arsip dan tanda tangan debug APK;
- pemeriksaan tipe Edge Function dengan Deno dan unit test bahwa ADMIN dapat memilih lima role, KA SPPG selalu dipaksa menjadi ASLAP, dan role operasional tidak dapat membuat akun;
- pengujian PostgreSQL dua tim untuk memastikan data, profil, keanggotaan, audit log, metadata foto, dan Storage tidak dapat dibaca/ditulis lintas tim;
- pengujian agar update offline lama tidak menimpa versi cloud yang lebih baru.

Pengujian CI tidak menggantikan uji akhir pada project Supabase pelanggan. Sebelum digunakan operasional, pemilik project tetap harus menjalankan migrasi, deploy Edge Function, membuat ADMIN pertama, dan menguji login serta sinkronisasi pada project miliknya.
