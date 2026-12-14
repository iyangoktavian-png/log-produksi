-- Add soft-delete marker so report deletions sync across offline devices.
-- Safe to run for both new and existing customer projects.
begin;
alter table public.production_reports
  add column if not exists deleted_at timestamptz;
commit;
