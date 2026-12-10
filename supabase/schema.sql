-- BERKALA: fondasi autentikasi untuk SATU instalasi pelanggan.
-- Buat satu project Supabase TERPISAH untuk setiap pembeli.
-- Jalankan SQL ini di Supabase SQL Editor pada project pelanggan tersebut.
-- Jangan pernah memasukkan service_role key ke browser atau GitHub.

create extension if not exists pgcrypto;

create table if not exists public.profiles (
  id uuid primary key references auth.users(id) on delete cascade,
  full_name text not null default '',
  role text not null default 'ASLAP'
    check (role in ('ADMIN','ASLAP','KA_SPPG','AG','AK')),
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
as $
  select exists (
    select 1 from public.profiles
    where id = auth.uid() and role = 'ADMIN' and active = true
  );
$;

-- ADMIN dan KA_SPPG boleh membuat akun melalui Edge Function.
-- Fungsi ini hanya pemeriksaan izin; tidak membuat akun secara langsung.
create or replace function public.berkala_can_create_accounts()
returns boolean
language sql
stable
security definer
set search_path = public
as $
  select exists (
    select 1 from public.profiles
    where id = auth.uid()
      and role in ('ADMIN', 'KA_SPPG')
      and active = true
  );
$;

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
    'ASLAP'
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
-- update public.profiles set role = 'ADMIN' where id = 'UUID-AKUN-ADMIN';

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

-- =========================
-- MANAJEMEN TIM PER INSTANSI
-- =========================

create table if not exists public.teams (
  id uuid primary key default gen_random_uuid(),
  name text not null check (char_length(trim(name)) between 2 and 80),
  description text not null default '',
  active boolean not null default true,
  created_by uuid not null references auth.users(id),
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);

create table if not exists public.team_members (
  team_id uuid not null references public.teams(id) on delete cascade,
  user_id uuid not null references public.profiles(id) on delete cascade,
  team_role text not null default 'member'
    check (team_role in ('leader','member')),
  joined_at timestamptz not null default now(),
  primary key (team_id, user_id)
);

create index if not exists team_members_user_id_idx
  on public.team_members(user_id);

create or replace function public.berkala_is_team_leader(target_team uuid)
returns boolean
language sql
stable
security definer
set search_path = public
as $$
  select exists (
    select 1 from public.team_members tm
    join public.profiles p on p.id = tm.user_id
    where tm.team_id = target_team
      and tm.user_id = auth.uid()
      and tm.team_role = 'leader'
      and p.active = true
  );
$$;

alter table public.teams enable row level security;
alter table public.team_members enable row level security;

-- Admin instansi dapat membuat/mengubah/menghapus tim.
drop policy if exists "teams_read_admin_or_member" on public.teams;
create policy "teams_read_admin_or_member"
on public.teams for select to authenticated
using (
  public.berkala_is_admin()
  or exists (
    select 1 from public.team_members tm
    where tm.team_id = teams.id and tm.user_id = auth.uid()
  )
);

drop policy if exists "teams_admin_insert" on public.teams;
create policy "teams_admin_insert"
on public.teams for insert to authenticated
with check (public.berkala_is_admin() and created_by = auth.uid());

drop policy if exists "teams_admin_update" on public.teams;
create policy "teams_admin_update"
on public.teams for update to authenticated
using (public.berkala_is_admin())
with check (public.berkala_is_admin());

drop policy if exists "teams_admin_delete" on public.teams;
create policy "teams_admin_delete"
on public.teams for delete to authenticated
using (public.berkala_is_admin());

-- Anggota hanya dapat melihat keanggotaan timnya sendiri.
-- Admin instansi dapat mengelola seluruh keanggotaan.
drop policy if exists "team_members_read_self_or_admin" on public.team_members;
create policy "team_members_read_self_or_admin"
on public.team_members for select to authenticated
using (user_id = auth.uid() or public.berkala_is_admin());

drop policy if exists "team_members_admin_insert" on public.team_members;
create policy "team_members_admin_insert"
on public.team_members for insert to authenticated
with check (public.berkala_is_admin());

drop policy if exists "team_members_admin_update" on public.team_members;
create policy "team_members_admin_update"
on public.team_members for update to authenticated
using (public.berkala_is_admin())
with check (public.berkala_is_admin());

drop policy if exists "team_members_admin_delete" on public.team_members;
create policy "team_members_admin_delete"
on public.team_members for delete to authenticated
using (public.berkala_is_admin());

-- Pembuatan akun baru harus dilakukan melalui Supabase Auth Admin API
-- di server/Edge Function yang memverifikasi sesi dan memanggil
-- berkala_can_create_accounts(). Hanya ADMIN dan KA_SPPG yang diizinkan.
-- Jangan panggil Auth Admin API dari browser dan jangan simpan service_role key
-- di aplikasi. Setelah akun dibuat, trigger di atas membuat profil default
-- dengan role ASLAP. Penetapan role selain ASLAP tetap kewenangan ADMIN.
