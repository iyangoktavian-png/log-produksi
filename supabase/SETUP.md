# BERKALA — setup per pelanggan

## Prinsip isolasi
- Buat **satu project Supabase milik pelanggan untuk setiap instalasi/tim pelanggan**.
- Jangan mengundang pengembang sebagai anggota project pelanggan.
- Jangan pernah memasukkan `service_role` key ke APK, file konfigurasi publik, atau GitHub.
- Jalankan berurutan: `supabase/schema.sql`, `supabase/migrations/20261212_team_isolation.sql`, lalu `supabase/migrations/20261213_offline_sync.sql` dan `supabase/migrations/20261214_report_tombstones.sql`.
- Migrasi `20261213_offline_sync.sql` menyiapkan tabel laporan dan bucket foto privat dengan kebijakan RLS berdasarkan tim.
- Migrasi `20261214_report_tombstones.sql` menambahkan penanda penghapusan laporan. Jika project sudah pernah menjalankan migrasi 20261213 versi lama, jalankan juga migrasi baru ini agar penghapusan tersinkron.
- Deploy Edge Function `create-account` dan set secret di project pelanggan.

## Bootstrap ADMIN pertama (dijalankan pemilik project)
1. Buat akun Auth pertama melalui Supabase Dashboard > Authentication > Users.
2. Salin UUID akun tersebut.
3. Jalankan SQL berikut di SQL Editor project milik pelanggan, ganti UUID dan nama tim:

```sql
with new_team as (
  insert into public.teams (name, description, created_by)
  values ('Tim Operasional', 'Tim internal pelanggan', 'UUID-AKUN-ADMIN')
  returning id
)
update public.profiles
set role = 'ADMIN',
    team_id = (select id from new_team),
    full_name = coalesce(nullif(full_name, ''), 'Administrator'),
    updated_at = now()
where id = 'UUID-AKUN-ADMIN';

insert into public.team_members (team_id, user_id, team_role)
select team_id, id, 'leader'
from public.profiles
where id = 'UUID-AKUN-ADMIN';
```

4. Matikan public sign-up setelah akun pertama dibuat; gunakan proses pembuatan akun dari panel BERKALA.
5. Set secret Edge Function di project tersebut: `SUPABASE_URL`, `SUPABASE_ANON_KEY`, `SUPABASE_SERVICE_ROLE_KEY`, dan `ALLOWED_ORIGIN`. Isi `ALLOWED_ORIGIN` dengan daftar origin persis yang dipisahkan koma, misalnya `https://iyangoktavian-png.github.io,https://appassets.androidplatform.net` (tambahkan origin hosting milik pelanggan jika berbeda). Endpoint menolak origin browser yang tidak terdaftar.
6. Masukkan URL dan anon/publishable key project pelanggan ke konfigurasi aplikasi. Anon/publishable key boleh ada di aplikasi; service-role key tidak boleh.

## Alur aplikasi dan sinkronisasi

- Saat pertama dibuka, aplikasi meminta URL project Supabase dan anon/publishable key milik instansi. Konfigurasi disimpan pada penyimpanan privat aplikasi/peramban di perangkat tersebut.
- Semua role wajib login. Aplikasi memeriksa profil aktif dan `team_id`; tanpa tim, akses laporan ditolak.
- Database lokal IndexedDB dibuat terpisah berdasarkan `team_id`, sehingga perangkat yang dipakai beberapa instansi tidak mencampur laporan antar-tim.
- Laporan dan foto disimpan lokal terlebih dahulu. Saat internet tersedia, aplikasi mengirim laporan ke `production_reports` dan foto ke bucket privat `berkala-private`.
- Saat aplikasi online kembali, data cloud ditarik ke perangkat. Konflik edit memakai waktu pembaruan terbaru; trigger database mencegah update lama menimpa versi yang lebih baru.
- Penghapusan laporan juga disinkronkan menggunakan penanda penghapusan (tombstone), termasuk pembersihan metadata dan foto cloud. Tombstone mencegah laporan lama muncul kembali pada perangkat lain.
- Tab Pengaturan menyediakan tombol **Sinkronkan sekarang** untuk mencoba ulang jika sinkronisasi tertunda.
- Data contoh lama pada database lokal lama tidak dihapus oleh perubahan ini. Data contoh tersebut tidak otomatis dipindahkan ke database tim.

## Batasan verifikasi

Implementasi login, database lokal per project/tim, sinkronisasi laporan/foto, dan sinkronisasi penghapusan telah ditambahkan pada branch pengembangan. CI menjalankan PostgreSQL untuk menguji isolasi dua tim, larangan perubahan team_id, dan pencegahan update offline yang usang. Edge Function juga diperiksa dengan Deno. Namun, alur lengkap masih perlu diuji terhadap project Supabase pelanggan yang nyata. Sebelum dipakai operasional, pemilik project wajib menjalankan semua migrasi berurutan, deploy Edge Function, membuat ADMIN pertama, lalu menguji login, pembuatan akun, sinkronisasi foto/laporan, serta pemisahan dua tim uji. Jangan menghapus backup atau data perangkat lama sampai pengujian migrasi data selesai.
