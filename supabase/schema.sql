-- BERKALA: fondasi autentikasi untuk SATU instalasi pelanggan.
-- Buat satu project Supabase TERPISAH untuk setiap pembeli.
-- Jalankan SQL ini di Supabase SQL Editor pada project pelanggan tersebut.
-- Jangan pernah memasukkan service_role key ke browser atau GitHub.

create extension if not exists pgcrypto;

create table if not exists public.profiles (
  id uuid primary key references auth.users(id) on delete cascade,
  full_name text not null default '',
  role text not null default 'petugas'
    check (role in ('admin','kepala_sppg','ahli_gizi','akuntan','kepala_dapur','petugas','relawan')),
  active boolean not null default true,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);

create or replace function public.berkala_is_admin()
returns boolean
language sql
stable
security definer
set search_path = public
as $$
  select exists (
    select 1 from public.profiles
    where id = auth.uid() and role = 'admin' and active = true
  );
$$;

alter table public.profiles enable row level security;

drop policy if exists "profile_read_self_or_admin" on public.profiles;
create policy "profile_read_self_or_admin"
on public.profiles for select to authenticated
using (id = auth.uid() or public.berkala_is_admin());

drop policy if exists "profile_update_self_or_admin" on public.profiles;
create policy "profile_update_self_or_admin"
on public.profiles for update to authenticated
using (id = auth.uid() or public.berkala_is_admin())
with check (
  public.berkala_is_admin()
  or (id = auth.uid() and role = (select p.role from public.profiles p where p.id = auth.uid()))
);

-- Buat profil otomatis saat akun Auth dibuat. Role awal selalu petugas.
create or replace function public.berkala_create_profile()
returns trigger
language plpgsql
security definer
set search_path = public
as $$
begin
  insert into public.profiles (id, full_name, role)
  values (
    new.id,
    coalesce(new.raw_user_meta_data->>'full_name', ''),
    'petugas'
  )
  on conflict (id) do nothing;
  return new;
end;
$$;

drop trigger if exists berkala_auth_user_created on auth.users;
create trigger berkala_auth_user_created
after insert on auth.users
for each row execute procedure public.berkala_create_profile();

-- Catatan: akun admin pertama harus dipromosikan secara manual oleh pemilik project
-- setelah membuat akun Auth pertama. Ganti UUID dengan ID akun tersebut:
-- update public.profiles set role = 'admin' where id = 'UUID-AKUN-ADMIN';

create table if not exists public.audit_logs (
  id uuid primary key default gen_random_uuid(),
  actor_id uuid references auth.users(id) on delete set null,
  action text not null,
  details jsonb not null default '{}'::jsonb,
  created_at timestamptz not null default now()
);
alter table public.audit_logs enable row level security;

drop policy if exists "audit_read_admin" on public.audit_logs;
create policy "audit_read_admin"
on public.audit_logs for select to authenticated
using (public.berkala_is_admin());

drop policy if exists "audit_insert_self" on public.audit_logs;
create policy "audit_insert_self"
on public.audit_logs for insert to authenticated
with check (actor_id = auth.uid());

-- Penting:
-- 1) Buat project Supabase berbeda untuk setiap pembeli.
-- 2) Aktifkan verifikasi email dan atur redirect URL aplikasi pelanggan.
-- 3) Jangan izinkan pendaftaran publik tanpa proses undangan/admin.
-- 4) Semua tabel data produksi yang ditambahkan kemudian wajib RLS.
-- 5) IndexedDB lama tetap berada di perangkat; migrasi/backup perlu dirancang
--    sebelum mengalihkan data produksi ke database online.
