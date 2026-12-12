-- CI RLS isolation test. Uses two users and two teams in one Supabase project.
insert into auth.users(id, raw_user_meta_data) values
('aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa','{"full_name":"Admin Tim A"}'),
('bbbbbbbb-bbbb-4bbb-8bbb-bbbbbbbbbbbb','{"full_name":"Admin Tim B"}');

insert into public.teams(id,name,description,created_by) values
('11111111-1111-4111-8111-111111111111','Tim A','Uji isolasi A','aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa'),
('22222222-2222-4222-8222-222222222222','Tim B','Uji isolasi B','bbbbbbbb-bbbb-4bbb-8bbb-bbbbbbbbbbbb');

update public.profiles set role='ADMIN',team_id='11111111-1111-4111-8111-111111111111'
where id='aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa';
update public.profiles set role='ADMIN',team_id='22222222-2222-4222-8222-222222222222'
where id='bbbbbbbb-bbbb-4bbb-8bbb-bbbbbbbbbbbb';

insert into public.team_members(team_id,user_id,team_role) values
('11111111-1111-4111-8111-111111111111','aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa','leader'),
('22222222-2222-4222-8222-222222222222','bbbbbbbb-bbbb-4bbb-8bbb-bbbbbbbbbbbb','leader');

insert into public.production_reports(team_id,report_date,payload,updated_by) values
('11111111-1111-4111-8111-111111111111','2026-12-01','{"date":"2026-12-01","updatedAt":1000}','aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa'),
('22222222-2222-4222-8222-222222222222','2026-12-01','{"date":"2026-12-01","updatedAt":1000}','bbbbbbbb-bbbb-4bbb-8bbb-bbbbbbbbbbbb');

-- A stale offline write must not replace a newer cloud version.
update public.production_reports
set payload='{"date":"2026-12-01","updatedAt":1}',
    updated_at='2000-01-01T00:00:00Z'
where team_id='11111111-1111-4111-8111-111111111111'
  and report_date='2026-12-01';

do $stale$
declare saved bigint;
begin
  select (payload->>'updatedAt')::bigint into saved
  from public.production_reports
  where team_id='11111111-1111-4111-8111-111111111111'
    and report_date='2026-12-01';
  if saved <> 1000 then
    raise exception 'Stale offline update overwrote newer report';
  end if;
end;
$stale$;

insert into public.production_photos(id,team_id,report_date,storage_path,content_type,updated_by) values
('photo-team-a','11111111-1111-4111-8111-111111111111','2026-12-01','11111111-1111-4111-8111-111111111111/2026-12-01/photo-team-a.jpg','image/jpeg','aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa'),
('photo-team-b','22222222-2222-4222-8222-222222222222','2026-12-01','22222222-2222-4222-8222-222222222222/2026-12-01/photo-team-b.jpg','image/jpeg','bbbbbbbb-bbbb-4bbb-8bbb-bbbbbbbbbbbb');

insert into storage.objects(bucket_id,name) values
('berkala-private','11111111-1111-4111-8111-111111111111/2026-12-01/photo-team-a.jpg'),
('berkala-private','22222222-2222-4222-8222-222222222222/2026-12-01/photo-team-b.jpg');

insert into public.audit_logs(actor_id,action,details) values
('aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa','test.seed','{"team":"A"}'),
('bbbbbbbb-bbbb-4bbb-8bbb-bbbbbbbbbbbb','test.seed','{"team":"B"}');

grant usage on schema public to authenticated;
grant select on public.profiles,public.teams,public.team_members,public.audit_logs to authenticated;
grant insert on public.audit_logs to authenticated;

-- Tim A must see only Tim A rows and cannot insert objects for Tim B.
begin;
set local role authenticated;
select set_config('request.jwt.claim.sub','aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa',true);
do $test$
declare n integer;
begin
  select count(*) into n from public.production_reports;
  if n <> 1 then raise exception 'Team A report visibility expected 1, got %', n; end if;
  select count(*) into n from public.production_reports where team_id='22222222-2222-4222-8222-222222222222';
  if n <> 0 then raise exception 'Team A can read Team B reports'; end if;
  update public.production_reports set deleted_at=now(),updated_at=now(),updated_by=auth.uid() where team_id='22222222-2222-4222-8222-222222222222';
  get diagnostics n = row_count;
  if n <> 0 then raise exception 'Team A changed Team B report deletion state'; end if;
  select count(*) into n from public.profiles where team_id='22222222-2222-4222-8222-222222222222';
  if n <> 0 then raise exception 'Team A can read Team B profiles'; end if;
  select count(*) into n from public.teams where id='22222222-2222-4222-8222-222222222222';
  if n <> 0 then raise exception 'Team A can read Team B team record'; end if;
  select count(*) into n from public.team_members where team_id='22222222-2222-4222-8222-222222222222';
  if n <> 0 then raise exception 'Team A can read Team B memberships'; end if;
  select count(*) into n from public.audit_logs where actor_id='bbbbbbbb-bbbb-4bbb-8bbb-bbbbbbbbbbbb';
  if n <> 0 then raise exception 'Team A can read Team B audit logs'; end if;
  select count(*) into n from public.production_photos where team_id='22222222-2222-4222-8222-222222222222';
  if n <> 0 then raise exception 'Team A can read Team B photo metadata'; end if;
  select count(*) into n from storage.objects where bucket_id='berkala-private' and name like '22222222-%';
  if n <> 0 then raise exception 'Team A can read Team B storage objects'; end if;
  delete from public.production_photos where team_id='22222222-2222-4222-8222-222222222222';
  get diagnostics n = row_count;
  if n <> 0 then raise exception 'Team A deleted Team B photo metadata'; end if;
  delete from storage.objects where bucket_id='berkala-private' and name like '22222222-%';
  get diagnostics n = row_count;
  if n <> 0 then raise exception 'Team A deleted Team B storage objects'; end if;
  begin
    insert into public.production_reports(team_id,report_date,payload,updated_by)
    values ('22222222-2222-4222-8222-222222222222','2026-12-02','{}',auth.uid());
    raise exception 'Team A inserted Team B report unexpectedly';
  exception when insufficient_privilege then null;
  end;
  begin
    insert into public.production_photos(id,team_id,report_date,storage_path,content_type,updated_by)
    values ('forbidden-photo-a','22222222-2222-4222-8222-222222222222','2026-12-02','22222222-2222-4222-8222-222222222222/2026-12-02/forbidden.jpg','image/jpeg',auth.uid());
    raise exception 'Team A inserted Team B photo metadata unexpectedly';
  exception when insufficient_privilege then null;
  end;
  begin
    update public.profiles set team_id='22222222-2222-4222-8222-222222222222' where id=auth.uid();
    raise exception 'Team A changed its own team assignment unexpectedly';
  exception when insufficient_privilege then null;
  end;
  begin
    insert into storage.objects(bucket_id,name)
    values ('berkala-private','22222222-2222-4222-8222-222222222222/2026-12-02/forbidden.jpg');
    raise exception 'Team A inserted Team B storage object unexpectedly';
  exception when insufficient_privilege then null;
  end;
end;
$test$;
rollback;

-- Tim B must see only Tim B rows and cannot insert objects for Tim A.
begin;
set local role authenticated;
select set_config('request.jwt.claim.sub','bbbbbbbb-bbbb-4bbb-8bbb-bbbbbbbbbbbb',true);
do $test$
declare n integer;
begin
  select count(*) into n from public.production_reports;
  if n <> 1 then raise exception 'Team B report visibility expected 1, got %', n; end if;
  select count(*) into n from public.production_reports where team_id='11111111-1111-4111-8111-111111111111';
  if n <> 0 then raise exception 'Team B can read Team A reports'; end if;
  update public.production_reports set deleted_at=now(),updated_at=now(),updated_by=auth.uid() where team_id='11111111-1111-4111-8111-111111111111';
  get diagnostics n = row_count;
  if n <> 0 then raise exception 'Team B changed Team A report deletion state'; end if;
  select count(*) into n from public.profiles where team_id='11111111-1111-4111-8111-111111111111';
  if n <> 0 then raise exception 'Team B can read Team A profiles'; end if;
  select count(*) into n from public.teams where id='11111111-1111-4111-8111-111111111111';
  if n <> 0 then raise exception 'Team B can read Team A team record'; end if;
  select count(*) into n from public.team_members where team_id='11111111-1111-4111-8111-111111111111';
  if n <> 0 then raise exception 'Team B can read Team A memberships'; end if;
  select count(*) into n from public.audit_logs where actor_id='aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa';
  if n <> 0 then raise exception 'Team B can read Team A audit logs'; end if;
  select count(*) into n from public.production_photos where team_id='11111111-1111-4111-8111-111111111111';
  if n <> 0 then raise exception 'Team B can read Team A photo metadata'; end if;
  select count(*) into n from storage.objects where bucket_id='berkala-private' and name like '11111111-%';
  if n <> 0 then raise exception 'Team B can read Team A storage objects'; end if;
  delete from public.production_photos where team_id='11111111-1111-4111-8111-111111111111';
  get diagnostics n = row_count;
  if n <> 0 then raise exception 'Team B deleted Team A photo metadata'; end if;
  delete from storage.objects where bucket_id='berkala-private' and name like '11111111-%';
  get diagnostics n = row_count;
  if n <> 0 then raise exception 'Team B deleted Team A storage objects'; end if;
  begin
    insert into public.production_reports(team_id,report_date,payload,updated_by)
    values ('11111111-1111-4111-8111-111111111111','2026-12-02','{}',auth.uid());
    raise exception 'Team B inserted Team A report unexpectedly';
  exception when insufficient_privilege then null;
  end;
  begin
    insert into public.production_photos(id,team_id,report_date,storage_path,content_type,updated_by)
    values ('forbidden-photo-b','11111111-1111-4111-8111-111111111111','2026-12-02','11111111-1111-4111-8111-111111111111/2026-12-02/forbidden.jpg','image/jpeg',auth.uid());
    raise exception 'Team B inserted Team A photo metadata unexpectedly';
  exception when insufficient_privilege then null;
  end;
  begin
    update public.profiles set team_id='11111111-1111-4111-8111-111111111111' where id=auth.uid();
    raise exception 'Team B changed its own team assignment unexpectedly';
  exception when insufficient_privilege then null;
  end;
  begin
    insert into storage.objects(bucket_id,name)
    values ('berkala-private','11111111-1111-4111-8111-111111111111/2026-12-02/forbidden.jpg');
    raise exception 'Team B inserted Team A storage object unexpectedly';
  exception when insufficient_privilege then null;
  end;
end;
$test$;
rollback;

select 'BERKALA team isolation RLS tests passed' as result;
