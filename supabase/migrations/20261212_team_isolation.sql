-- BERKALA tenant/team isolation hardening
-- Apply AFTER supabase/schema.sql in each customer-owned Supabase project.
-- One project per customer; never share a project across unrelated customers.

begin;

alter table public.profiles
  add column if not exists team_id uuid references public.teams(id) on delete restrict;

create index if not exists profiles_team_id_idx on public.profiles(team_id);

-- A user's team is resolved only from their own authenticated profile.
create or replace function public.berkala_my_team_id()
returns uuid
language sql
stable
security definer
set search_path = public
as $$
  select p.team_id
  from public.profiles p
  where p.id = auth.uid() and p.active = true
  limit 1;
$$;

-- Replace global-admin semantics with team-scoped authorization.
create or replace function public.berkala_is_admin()
returns boolean
language sql
stable
security definer
set search_path = public
as $$
  select exists (
    select 1 from public.profiles p
    where p.id = auth.uid()
      and p.role = 'ADMIN'
      and p.active = true
      and p.team_id is not null
  );
$$;

create or replace function public.berkala_can_create_accounts()
returns boolean
language sql
stable
security definer
set search_path = public
as $$
  select exists (
    select 1 from public.profiles p
    where p.id = auth.uid()
      and p.role in ('ADMIN', 'KA_SPPG')
      and p.active = true
      and p.team_id is not null
  );
$$;

-- Do not allow an administrator to see another team's profiles.
drop policy if exists "profile_read_self_or_admin" on public.profiles;
drop policy if exists "profiles_read_own_team" on public.profiles;
create policy "profiles_read_own_team"
on public.profiles for select to authenticated
using (
  id = auth.uid()
  or (team_id is not null and team_id = public.berkala_my_team_id())
);

-- Users may not directly change their team, role, or active state.
revoke insert, update, delete on public.profiles from authenticated;

-- Every profile can only be attached to one team. The trusted account
-- Edge Function assigns the caller's team after creating the Auth user.
create or replace function public.berkala_create_profile()
returns trigger
language plpgsql
security definer
set search_path = public
as $$
begin
  insert into public.profiles (id, full_name, role, active, team_id)
  values (
    new.id,
    coalesce(new.raw_user_meta_data->>'full_name', ''),
    'ASLAP',
    true,
    null
  )
  on conflict (id) do nothing;
  return new;
end;
$$;

-- Team visibility and membership are strictly limited to the caller's team.
drop policy if exists "teams_read_admin_or_member" on public.teams;
drop policy if exists "teams_admin_insert" on public.teams;
drop policy if exists "teams_admin_update" on public.teams;
drop policy if exists "teams_admin_delete" on public.teams;
drop policy if exists "teams_read_own_team" on public.teams;
create policy "teams_read_own_team"
on public.teams for select to authenticated
using (id = public.berkala_my_team_id());

drop policy if exists "team_members_read_self_or_admin" on public.team_members;
drop policy if exists "team_members_admin_insert" on public.team_members;
drop policy if exists "team_members_admin_update" on public.team_members;
drop policy if exists "team_members_admin_delete" on public.team_members;
drop policy if exists "team_members_read_own_team" on public.team_members;
create policy "team_members_read_own_team"
on public.team_members for select to authenticated
using (team_id = public.berkala_my_team_id());

-- Membership writes are server-only. This prevents a user from adding
-- themselves to another team or elevating their team_role.
revoke insert, update, delete on public.team_members from authenticated;

-- Audit records are visible only to the team that generated them.
drop policy if exists "audit_read_admin" on public.audit_logs;
drop policy if exists "audit_read_own_team" on public.audit_logs;
create policy "audit_read_own_team"
on public.audit_logs for select to authenticated
using (
  exists (
    select 1 from public.profiles actor
    where actor.id = audit_logs.actor_id
      and actor.team_id = public.berkala_my_team_id()
  )
);

drop policy if exists "audit_insert_self" on public.audit_logs;
create policy "audit_insert_self"
on public.audit_logs for insert to authenticated
with check (actor_id = auth.uid());

-- A profile with no team is intentionally unable to use team features.
-- The project owner must create the first team and assign the first ADMIN
-- using the owner-only bootstrap SQL documented in supabase/SETUP.md.

commit;
