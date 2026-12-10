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
- `supabase/config.example.js`: contoh konfigurasi publik untuk frontend (isi saat deployment, jangan masukkan rahasia).

## Langkah pemasangan per pelanggan
1. Buat project Supabase baru atas nama pelanggan.
2. Jalankan seluruh `supabase/schema.sql` di SQL Editor project tersebut.
3. Aktifkan Auth email/password, verifikasi email, dan batasi sign-up publik.
4. Buat akun admin pertama melalui Supabase Auth.
5. Ambil UUID akun admin dari Authentication > Users, lalu jalankan perintah UPDATE admin yang dikomentari di SQL.
6. Deploy salinan aplikasi ke hosting milik pelanggan dengan URL dan anon key project pelanggan.
7. Uji dua akun berbeda dan pastikan tidak dapat membaca data satu sama lain.

## Status pekerjaan
Ini adalah **fondasi database/auth**, belum merupakan fitur login yang selesai di UI. Aplikasi saat ini masih menyimpan catatan produksi di IndexedDB lokal. Sebelum login dinyatakan siap, perlu integrasi Supabase Auth pada `index.html`, migrasi data yang aman, fungsi admin untuk undangan/pengelolaan akun, dan pengujian RLS pada seluruh tabel produksi.

## Peran awal
`admin`, `kepala_sppg`, `ahli_gizi`, `akuntan`, `kepala_dapur`, `petugas`, `relawan`.

Hak akses rinci harus ditegakkan di server/database, bukan hanya dengan menyembunyikan tombol di browser.
