-- BERKALA offline-first cloud sync foundation.
-- Apply after 20261212_team_isolation.sql in each customer-owned Supabase project.
-- Every record is scoped to the authenticated user's active team.

begin;

create table if not exists public.production_reports (
  id uuid primary key default gen_random_uuid(),
  team_id uuid not null references public.teams(id) on delete cascade,
  report_date date not null,
  payload jsonb not null,
  updated_by uuid not null references auth.users(id),
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  unique (team_id, report_date)
);

alter table public.production_reports add column if not exists deleted_at timestamptz;

create index if not exists production_reports_team_date_idx
  on public.production_reports(team_id, report_date desc);

alter table public.production_reports enable row level security;

drop policy if exists "production_reports_select_team" on public.production_reports;
create policy "production_reports_select_team"
on public.production_reports for select to authenticated
using (team_id = public.berkala_my_team_id());

drop policy if exists "production_reports_insert_team" on public.production_reports;
create policy "production_reports_insert_team"
on public.production_reports for insert to authenticated
with check (
  team_id = public.berkala_my_team_id()
  and updated_by = auth.uid()
);

drop policy if exists "production_reports_update_team" on public.production_reports;
create policy "production_reports_update_team"
on public.production_reports for update to authenticated
using (team_id = public.berkala_my_team_id())
with check (
  team_id = public.berkala_my_team_id()
  and updated_by = auth.uid()
);

drop policy if exists "production_reports_delete_team" on public.production_reports;
create policy "production_reports_delete_team"
on public.production_reports for delete to authenticated
using (team_id = public.berkala_my_team_id());

grant select, insert, update, delete on public.production_reports to authenticated;
revoke all on public.production_reports from anon;

-- Photo binaries live in a private Storage bucket. The object path must begin
-- with the caller's team UUID: <team_id>/<report_date>/<photo_id>.
insert into storage.buckets (id, name, public, file_size_limit, allowed_mime_types)
values (
  'berkala-private',
  'berkala-private',
  false,
  10485760,
  array['image/jpeg','image/png','image/webp']
)
on conflict (id) do update set
  public = false,
  file_size_limit = 10485760,
  allowed_mime_types = array['image/jpeg','image/png','image/webp'];

drop policy if exists "berkala_storage_select_team" on storage.objects;
create policy "berkala_storage_select_team"
on storage.objects for select to authenticated
using (
  bucket_id = 'berkala-private'
  and public.berkala_my_team_id() is not null
  and split_part(name, '/', 1) = public.berkala_my_team_id()::text
);

drop policy if exists "berkala_storage_insert_team" on storage.objects;
create policy "berkala_storage_insert_team"
on storage.objects for insert to authenticated
with check (
  bucket_id = 'berkala-private'
  and public.berkala_my_team_id() is not null
  and split_part(name, '/', 1) = public.berkala_my_team_id()::text
);

drop policy if exists "berkala_storage_update_team" on storage.objects;
create policy "berkala_storage_update_team"
on storage.objects for update to authenticated
using (
  bucket_id = 'berkala-private'
  and public.berkala_my_team_id() is not null
  and split_part(name, '/', 1) = public.berkala_my_team_id()::text
)
with check (
  bucket_id = 'berkala-private'
  and public.berkala_my_team_id() is not null
  and split_part(name, '/', 1) = public.berkala_my_team_id()::text
);

drop policy if exists "berkala_storage_delete_team" on storage.objects;
create policy "berkala_storage_delete_team"
on storage.objects for delete to authenticated
using (
  bucket_id = 'berkala-private'
  and public.berkala_my_team_id() is not null
  and split_part(name, '/', 1) = public.berkala_my_team_id()::text
);

create table if not exists public.production_photos (
  id text primary key,
  team_id uuid not null references public.teams(id) on delete cascade,
  report_date date not null,
  storage_path text not null,
  content_type text not null check (content_type in ('image/jpeg','image/png','image/webp')),
  updated_by uuid not null references auth.users(id),
  updated_at timestamptz not null default now(),
  unique (team_id, storage_path)
);

create index if not exists production_photos_team_date_idx
  on public.production_photos(team_id, report_date);

alter table public.production_photos enable row level security;

drop policy if exists "production_photos_select_team" on public.production_photos;
create policy "production_photos_select_team"
on public.production_photos for select to authenticated
using (team_id = public.berkala_my_team_id());

drop policy if exists "production_photos_insert_team" on public.production_photos;
create policy "production_photos_insert_team"
on public.production_photos for insert to authenticated
with check (
  team_id = public.berkala_my_team_id()
  and updated_by = auth.uid()
  and split_part(storage_path, '/', 1) = team_id::text
);

drop policy if exists "production_photos_update_team" on public.production_photos;
create policy "production_photos_update_team"
on public.production_photos for update to authenticated
using (team_id = public.berkala_my_team_id())
with check (
  team_id = public.berkala_my_team_id()
  and updated_by = auth.uid()
  and split_part(storage_path, '/', 1) = team_id::text
);

drop policy if exists "production_photos_delete_team" on public.production_photos;
create policy "production_photos_delete_team"
on public.production_photos for delete to authenticated
using (team_id = public.berkala_my_team_id());

grant select, insert, update, delete on public.production_photos to authenticated;
revoke all on public.production_photos from anon;


-- Reject stale client writes if another device has already synced a newer edit.
create or replace function public.berkala_keep_latest_report()
returns trigger
language plpgsql
set search_path = public
as $berkala$
begin
  if old.updated_at > new.updated_at then
    return old;
  end if;
  return new;
end;
$berkala$;
drop trigger if exists berkala_keep_latest_report_trigger on public.production_reports;
create trigger berkala_keep_latest_report_trigger
before update on public.production_reports
for each row execute function public.berkala_keep_latest_report();

commit;
