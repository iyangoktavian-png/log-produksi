# BERKALA — fondasi instalasi mandiri

Repository ini adalah aplikasi PWA satu-instansi. Model penjualan yang dipilih:
**satu salinan aplikasi + satu project database Supabase terpisah untuk setiap pembeli.**

## Prinsip privasi
- Setiap pembeli membuat/memiliki project Supabase sendiri.
- Pemilik produk BERKALA tidak diberi akses ke project atau data pelanggan.
- Jangan menggunakan satu project database bersama untuk model cabang mandiri.
- Jangan pernah memasukkan Supabase `service_role` key ke file frontend, GitHub, atau APK.
- Kunci `anon/publishable` boleh digunakan di frontend hanya bersama RLS yang benar.

## Berkas fondasi
- `supabase/schema.sql`: profil, peran, audit log, dan kebijakan RLS awal.
- `berkala-config.example.js`: contoh konfigurasi publik untuk frontend.
- `akun.html`: panel login dan pembuatan akun.
- `supabase/functions/create-account/index.ts`: Edge Function yang memeriksa peran sebelum membuat akun menggunakan Auth Admin API.
- `supabase/config.toml`: mewajibkan JWT pada Edge Function.

## Langkah pemasangan per pelanggan
1. Buat project Supabase baru atas nama pelanggan.
2. Jalankan seluruh `supabase/schema.sql` di SQL Editor project tersebut.
3. Di Authentication > Providers, aktifkan Email. Nonaktifkan public sign-ups agar pengguna tidak dapat mendaftar sendiri.
4. Di Authentication > Users, buat pengguna pertama secara manual melalui Dashboard. Tetapkan password awal yang kuat.
5. Salin UUID pengguna pertama. Di SQL Editor jalankan `update public.profiles set role = 'ADMIN' where id = 'UUID-AKUN-ADMIN';` dengan UUID yang benar.
6. Salin `berkala-config.example.js` menjadi `berkala-config.js`, lalu isi URL dan anon/publishable key project pelanggan. File ini tidak boleh di-commit ke GitHub.
7. Pasang Supabase CLI pada komputer pengelola dan login ke project pelanggan. Simpan URL, anon key, dan service-role key sebagai secrets Edge Function. Contoh: `supabase secrets set --project-ref REF_PROJECT SUPABASE_URL=https://PROJECT.supabase.co SUPABASE_ANON_KEY=ANON_KEY SUPABASE_SERVICE_ROLE_KEY=SERVICE_ROLE_KEY ALLOWED_ORIGIN=https://DOMAIN-APLIKASI`.
8. Deploy Edge Function: `supabase functions deploy create-account --project-ref REF_PROJECT`.
9. Deploy salinan aplikasi ke hosting milik pelanggan. Pastikan `akun.html` dan `berkala-config.js` ikut terpasang.
10. Uji login ADMIN, KA SPPG, dan akun lain; pastikan hanya ADMIN/KA SPPG dapat membuat akun, KA SPPG hanya dapat membuat ASLAP, dan akun lain ditolak.

Jangan kirim service-role key melalui chat, email biasa, atau memasukkannya ke file frontend. Jalankan perintah secrets pada komputer pengelola yang tepercaya.

## Status pekerjaan
Panel pembuatan akun kini tersedia di `akun.html` dan dapat dibuka dari Pengaturan. Skema SQL juga menutup perubahan profil langsung dari browser; perubahan role/status hanya dilakukan oleh proses server tepercaya. Ini bukan login penuh untuk seluruh aplikasi: halaman pencatatan utama masih menyimpan laporan di IndexedDB lokal. Integrasi sesi login ke seluruh aplikasi, migrasi data lokal ke Supabase, pengelolaan tim melalui UI, serta pengujian RLS semua tabel produksi masih merupakan pekerjaan lanjutan.

## Lima jenis akun resmi
- `ADMIN`: mengelola akun, kelompok, dan pengaturan instansi; dapat membuat akun.
- `ASLAP`: asisten lapangan.
- `KA_SPPG`: kepala SPPG; juga dapat membuat akun anggota.
- `AG`: ahli gizi.
- `AK`: akuntan.

Akun baru mendapat peran awal `ASLAP`. ADMIN dapat menetapkan peran lain melalui proses pengelolaan akun yang aman. KA_SPPG boleh membuat akun, tetapi tidak otomatis mendapat kewenangan mengubah jabatan/peran akun. Tidak ada jenis akun relawan atau petugas tambahan di luar lima peran tersebut.

Hak akses rinci harus ditegakkan di server/database, bukan hanya dengan menyembunyikan tombol di browser.


## Manajemen tim
Skema juga menambahkan:
- `teams`: kelompok kerja yang dibuat Admin instansi.
- `team_members`: daftar anggota dan penanda pemimpin tim (`leader`) atau anggota (`member`).
- Kebijakan RLS: anggota hanya dapat membaca keanggotaan dirinya; Admin instansi mengelola tim dan keanggotaannya.

Contoh kelompok: Dapur, Persiapan, Pengolahan, Pemorsian/Pengemasan, Distribusi, dan Administrasi. Nama kelompok dapat dibuat sesuai kebutuhan tiap instansi.

## Pembuatan akun anggota
Akun anggota tidak dibuat dengan menyimpan password sendiri di tabel aplikasi. Integrasi UI harus memanggil Supabase Auth melalui fungsi server/Edge Function yang memeriksa sesi pemanggil dengan `berkala_can_create_accounts()`. Hanya `ADMIN` dan `KA_SPPG` aktif yang boleh membuat akun. Fungsi server membuat akun dengan Auth Admin API, lalu trigger database membuat profil dengan role awal `ASLAP`. Perubahan role tetap kewenangan `ADMIN`. Jangan pernah menerima role dari input pengguna tanpa validasi server. Service-role key hanya boleh berada di server/Edge Function, tidak pernah di browser atau APK.

Catatan: skema tim adalah lapisan database awal. UI untuk mengelola tim belum dipasang.

## Panel pembuatan akun
- Buka `akun.html` dari menu Pengaturan.
- Login menggunakan akun ADMIN atau KA SPPG yang sudah dibuat dan diberi role melalui langkah bootstrap.
- ADMIN dapat memilih salah satu dari lima role resmi.
- KA SPPG hanya dapat membuat akun baru dengan role `ASLAP`; server memaksa role ini meskipun permintaan browser dimodifikasi.
- Password awal minimal 10 karakter dan diproses oleh Supabase Auth, bukan disimpan dalam tabel profil.
- Pembuatan akun dicatat ke `audit_logs`.
- Edge Function memverifikasi JWT dan memeriksa role/active dari database sebelum memakai Auth Admin API.

Penting: halaman panel ini membuat akun Auth, tetapi belum mengintegrasikan login dan pembatasan akses pada seluruh layar pencatatan. Jangan menganggap seluruh data produksi sudah terlindungi oleh login sampai integrasi aplikasi utama dan RLS tabel produksi selesai diuji.
