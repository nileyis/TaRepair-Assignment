-- Run as the SQL editor owner in the TARepair development project.
-- Existing development accounts are required. All test writes roll back.
begin;

create temporary table workflow_fixture as
select
  (select id from public.profiles where role = 'admin' order by id limit 1) as admin_id,
  (select id from public.profiles where role = 'student' order by id limit 1) as student_id,
  (select id from public.profiles where role = 'student' order by id offset 1 limit 1) as other_id,
  (select id from public.maintenance_teams where active order by id limit 1) as team_id,
  (select id from public.maintenance_teams where active order by id offset 1 limit 1) as other_team_id,
  'RLS verification ' || gen_random_uuid()::text as title;
grant select on workflow_fixture to authenticated;

set local role authenticated;
do $test$
declare
  fixture record;
  issue_id uuid;
  original_version timestamptz;
  issue_version timestamptz;
  due_date date := (now() at time zone 'Asia/Kuala_Lumpur')::date + 2;
begin
  select * into strict fixture from workflow_fixture;
  if fixture.admin_id is null or fixture.student_id is null or fixture.other_id is null
     or fixture.team_id is null or fixture.other_team_id is null then
    raise exception 'The workflow test requires an admin, two students and two active teams';
  end if;

  perform set_config('request.jwt.claims', jsonb_build_object('sub', fixture.student_id, 'role', 'authenticated')::text, true);
  insert into public.reports(reporter_id, title, description, location, category)
    values (fixture.student_id, fixture.title, 'Synthetic test fixture', 'Test building', 'Facilities')
    returning id, updated_at into issue_id, original_version;

  begin
    update public.profiles set role = 'admin' where id = fixture.student_id;
    raise exception 'Student role escalation succeeded unexpectedly';
  exception when insufficient_privilege then null;
  end;
  begin
    update public.reports set status = 'Resolved' where id = issue_id;
    raise exception 'Direct student status update succeeded unexpectedly';
  exception when insufficient_privilege then null;
  end;
  begin
    perform public.assign_maintenance(issue_id, fixture.team_id, 'High', due_date, '', original_version);
    raise exception 'Student assignment RPC succeeded unexpectedly';
  exception when insufficient_privilege then null;
  end;
  if public.get_admin_dashboard_statistics() is not null then
    raise exception 'Student could access dashboard statistics';
  end if;

  perform set_config('request.jwt.claims', jsonb_build_object('sub', fixture.other_id, 'role', 'authenticated')::text, true);
  if exists (select from public.reports where id = issue_id) then
    raise exception 'Another student could access the report';
  end if;

  perform set_config('request.jwt.claims', jsonb_build_object('sub', fixture.admin_id, 'role', 'authenticated')::text, true);
  perform public.assign_maintenance(issue_id, fixture.team_id, 'High', due_date, 'Initial assignment', original_version);
  select updated_at into strict issue_version from public.admin_report_list
    where id = issue_id and status = 'In Progress' and team_id = fixture.team_id;
  begin
    perform public.assign_maintenance(issue_id, fixture.team_id, 'Medium', due_date, '', original_version);
    raise exception 'A stale version succeeded unexpectedly';
  exception when raise_exception then
    if sqlerrm <> 'Report changed; refresh and retry' then raise; end if;
  end;
  perform public.assign_maintenance(issue_id, fixture.team_id, 'Medium', due_date, 'Edited assignment', issue_version);
  select updated_at into strict issue_version from public.admin_report_list where id = issue_id;
  perform public.assign_maintenance(issue_id, fixture.other_team_id, 'Urgent', due_date, 'New team', issue_version, 'Schedule capacity');
  select updated_at into strict issue_version from public.admin_report_list
    where id = issue_id and team_id = fixture.other_team_id and priority = 'Urgent';
  perform public.update_report_status(issue_id, false, 'Parts ordered', null, issue_version);
  select updated_at into strict issue_version from public.admin_report_list where id = issue_id and status = 'In Progress';
  perform public.update_report_status(issue_id, true, 'Repaired and inspected', null, issue_version);
  if not exists (select from public.admin_report_list
    where id = issue_id and status = 'Resolved' and completion_remarks = 'Repaired and inspected')
    or (select count(*) from public.maintenance_assignments where report_id = issue_id) <> 1
    or (select count(*) from public.report_activity where report_id = issue_id) <> 6 then
    raise exception 'Lifecycle, single assignment or activity audit check failed';
  end if;

  perform set_config('request.jwt.claims', jsonb_build_object('sub', fixture.student_id, 'role', 'authenticated')::text, true);
  if (select count(*) from public.notifications where report_id = issue_id) <> 5 then
    raise exception 'Expected one owner notification per admin operation';
  end if;
  perform set_config('request.jwt.claims', jsonb_build_object('sub', fixture.other_id, 'role', 'authenticated')::text, true);
  if exists (select from public.notifications where report_id = issue_id) then
    raise exception 'Another student could read the owner notifications';
  end if;
end;
$test$;
reset role;
rollback;

select 'Admin lifecycle, version checks, RLS, audit and notifications passed' as result;
