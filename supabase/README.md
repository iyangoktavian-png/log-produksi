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

Catatan: skema tim ini adalah lapisan database awal. Fitur layar Admin untuk membuat tim, mengundang anggota, mengubah peran, dan mengatur hak akses belum dipasang pada aplikasi.
