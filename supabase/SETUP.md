# BERKALA — setup per pelanggan

## Prinsip isolasi
- Buat **satu project Supabase milik pelanggan untuk setiap instalasi/tim pelanggan**.
- Jangan mengundang pengembang sebagai anggota project pelanggan.
- Jangan pernah memasukkan `service_role` key ke APK, file konfigurasi publik, atau GitHub.
- Jalankan `supabase/schema.sql`, lalu `supabase/migrations/20261212_team_isolation.sql`.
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

5. Matikan public sign-up setelah akun pertama dibuat; gunakan proses pembuatan akun dari panel BERKALA.
6. Set secret Edge Function di project tersebut: `SUPABASE_URL`, `SUPABASE_ANON_KEY`, `SUPABASE_SERVICE_ROLE_KEY`, dan `ALLOWED_ORIGIN`. Isi `ALLOWED_ORIGIN` dengan daftar origin persis yang dipisahkan koma, misalnya `https://iyangoktavian-png.github.io,https://appassets.androidplatform.net` (tambahkan origin hosting milik pelanggan jika berbeda). Endpoint menolak origin browser yang tidak terdaftar.
6. Masukkan URL dan anon/publishable key project pelanggan ke konfigurasi aplikasi. Anon/publishable key boleh ada di aplikasi; service-role key tidak boleh.

## Batasan status saat ini
Skema ini mengunci profil, tim, keanggotaan, dan audit log ke team_id. Data laporan produksi/foto aplikasi saat ini masih disimpan lokal di IndexedDB; sinkronisasi cloud untuk seluruh laporan/foto belum tersedia. Jangan menganggap data lokal sudah tersinkron atau menghapus data perangkat sebelum fitur sinkronisasi selesai diuji.
\n\n## Status sinkronisasi\n\nMigrasi `20261213_offline_sync.sql` baru menyiapkan backend laporan dan penyimpanan foto privat yang dibatasi per tim. Sinkronisasi otomatis dari IndexedDB aplikasi ke tabel/bucket tersebut belum diimplementasikan dan belum boleh dianggap aktif. Aplikasi tetap menyimpan data lokal sampai fitur sinkronisasi dan uji konflik selesai.\n