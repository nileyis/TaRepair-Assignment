
drop policy if exists tarepair_media_delete on storage.objects;
drop policy if exists tarepair_media_insert on storage.objects;
drop policy if exists tarepair_media_read on storage.objects;
drop trigger if exists on_auth_user_created on auth.users;
drop view if exists public.report_details_view;
drop function if exists public.admin_assign_report(uuid,text,text,date,text,text);
drop function if exists public.admin_resolve_report(uuid,text);
drop table if exists public.notifications;
drop table if exists public.report_activity;
drop table if exists public.maintenance_assignments;
drop table if exists public.reports;
drop table if exists public.maintenance_teams;
drop table if exists public.profiles;
drop function if exists public.create_profile();
drop function if exists public.is_admin();
drop sequence if exists public.report_activity_id_seq;

create table public.profiles (
 id uuid primary key references auth.users(id) on delete cascade,
 full_name text not null default 'Student' check(length(trim(full_name)) between 1 and 100),
 role text not null default 'student' check(role in ('student','admin')),
 student_id text unique check(student_id ~ '^[0-9]{7}$'),
 faculty text check(length(faculty)<=100),
 created_at timestamptz not null default now(),
 updated_at timestamptz not null default now()
);
create table public.maintenance_teams (
 id uuid primary key default gen_random_uuid(),
 name text not null unique,
 description text not null default '',
 active boolean not null default true,
 created_at timestamptz not null default now()
);
create table public.reports (
 id uuid primary key default gen_random_uuid(),
 reference text not null unique default ('RPT-' || upper(substr(replace(gen_random_uuid()::text,'-',''),1,12))),
 reporter_id uuid not null references public.profiles(id),
 title text not null check(length(trim(title)) between 1 and 150),
 description text not null check(length(trim(description)) between 1 and 2000),
 location text not null check(length(trim(location)) between 1 and 200),
 category text not null check(category in ('Electrical','Plumbing','Facilities','Cleaning','General Maintenance')),
 image_path text,
 status text not null default 'Pending' check(status in ('Pending','In Progress','Resolved')),
 created_at timestamptz not null default now(),
 updated_at timestamptz not null default now(),
 resolved_at timestamptz,
 resolved_by uuid references public.profiles(id),
 completion_remarks text,
 completion_image_path text,
 check ((status='Resolved' and resolved_at is not null and resolved_by is not null and length(trim(completion_remarks)) between 1 and 1000) or (status<>'Resolved' and resolved_at is null and resolved_by is null and completion_remarks is null and completion_image_path is null))
);
create table public.maintenance_assignments (
 id uuid primary key default gen_random_uuid(),
 report_id uuid not null unique references public.reports(id) on delete cascade,
 team_id uuid not null references public.maintenance_teams(id),
 assigned_by uuid not null references public.profiles(id),
 priority text not null check(priority in ('Low','Medium','High','Urgent')),
 target_date date not null,
 remarks text not null default '' check(length(remarks)<=1000),
 assigned_at timestamptz not null default now(),
 updated_at timestamptz not null default now()
);
create table public.report_activity (
 id uuid primary key default gen_random_uuid(),
 report_id uuid not null references public.reports(id) on delete cascade,
 actor_id uuid not null references public.profiles(id),
 activity_type text not null,
 previous_status text,
 new_status text,
 description text not null,
 remarks text,
 changes jsonb,
 created_at timestamptz not null default now()
);
create table public.notifications (
 id uuid primary key default gen_random_uuid(),
 recipient_id uuid not null references public.profiles(id) on delete cascade,
 report_id uuid not null references public.reports(id) on delete cascade,
 title text not null,
 message text not null,
 is_read boolean not null default false,
 created_at timestamptz not null default now()
);
create index reports_reporter_idx on public.reports(reporter_id);
create index reports_status_created_idx on public.reports(status,created_at desc);
create index assignments_team_deadline_idx on public.maintenance_assignments(team_id,target_date);
create index activity_report_created_idx on public.report_activity(report_id,created_at);
create index notifications_recipient_created_idx on public.notifications(recipient_id,created_at desc);
insert into public.maintenance_teams(name,description) values
 ('Electrical','Power, lighting and electrical equipment'),('Plumbing','Water supply, leaks and drainage'),('Facilities','Buildings, fixtures and furniture'),('Cleaning','Campus cleanliness and hygiene'),('General Maintenance','General campus maintenance');

create schema if not exists tarepair_private;
revoke all on schema tarepair_private from public,anon,authenticated;
grant usage on schema tarepair_private to authenticated;
create function tarepair_private.is_admin() returns boolean language sql stable security definer set search_path='' as $$
 select exists(select 1 from public.profiles where id=auth.uid() and role='admin');
$$;
revoke all on function tarepair_private.is_admin() from public,anon;
grant execute on function tarepair_private.is_admin() to authenticated;
create function tarepair_private.new_profile() returns trigger language plpgsql security definer set search_path='' as $$
begin
 insert into public.profiles(id,full_name) values(new.id,coalesce(nullif(left(trim(new.raw_user_meta_data->>'full_name'),100),''),'Student'));
 return new;
end;$$;
revoke all on function tarepair_private.new_profile() from public,anon,authenticated;
create trigger on_auth_user_created after insert on auth.users for each row execute function tarepair_private.new_profile();

insert into public.profiles(id,full_name) select id,'Student' from auth.users;
do $$ begin
 if to_regclass('tarepair_legacy_backup_20261209.profiles') is not null then
 execute 'update public.profiles p set full_name=coalesce(nullif(left(trim(b.full_name),100),''''),''Student''), role=case when b.role=''admin'' then ''admin'' else ''student'' end from tarepair_legacy_backup_20261209.profiles b where b.id=p.id';
 end if;
end $$;
create function tarepair_private.touch_profile() returns trigger language plpgsql set search_path='' as $$ begin new.updated_at=now(); return new; end $$;
create trigger profile_timestamp before update on public.profiles for each row execute function tarepair_private.touch_profile();
create function tarepair_private.validate_report_insert() returns trigger language plpgsql set search_path='' as $$
begin
 if new.image_path is not null and (new.image_path not like 'v2/reports/'||new.reporter_id::text||'/%' or not exists(select 1 from storage.objects where bucket_id='tarepair-media' and name=new.image_path)) then raise exception 'Invalid report evidence'; end if;
 return new;
end $$;
create trigger report_evidence_check before insert on public.reports for each row execute function tarepair_private.validate_report_insert();
create function tarepair_private.log_submission() returns trigger language plpgsql security definer set search_path='' as $$
begin
 insert into public.report_activity(report_id,actor_id,activity_type,new_status,description) values(new.id,new.reporter_id,'Report Submitted','Pending','Report submitted');
 return new;
end $$;
revoke all on function tarepair_private.log_submission() from public,anon,authenticated;
create trigger report_submitted after insert on public.reports for each row execute function tarepair_private.log_submission();

alter table public.profiles enable row level security;
alter table public.reports enable row level security;
alter table public.maintenance_teams enable row level security;
alter table public.maintenance_assignments enable row level security;
alter table public.report_activity enable row level security;
alter table public.notifications enable row level security;
revoke all on public.profiles,public.reports,public.maintenance_teams,public.maintenance_assignments,public.report_activity,public.notifications from public,anon,authenticated;
grant select on public.profiles,public.reports,public.maintenance_teams,public.maintenance_assignments,public.report_activity,public.notifications to authenticated;
grant update(full_name,student_id,faculty) on public.profiles to authenticated;
grant insert(reporter_id,title,description,location,category,image_path) on public.reports to authenticated;
grant update(is_read) on public.notifications to authenticated;
create policy profiles_read on public.profiles for select to authenticated using(id=(select auth.uid()) or (select tarepair_private.is_admin()));
create policy profiles_edit on public.profiles for update to authenticated using(id=(select auth.uid())) with check(id=(select auth.uid()));
create policy reports_read on public.reports for select to authenticated using(reporter_id=(select auth.uid()) or (select tarepair_private.is_admin()));
create policy reports_submit on public.reports for insert to authenticated with check(reporter_id=(select auth.uid()) and status='Pending');
create policy teams_read on public.maintenance_teams for select to authenticated using((select tarepair_private.is_admin()));
create policy assignments_read on public.maintenance_assignments for select to authenticated using((select tarepair_private.is_admin()) or exists(select 1 from public.reports r where r.id=report_id and r.reporter_id=(select auth.uid())));
create policy activity_read on public.report_activity for select to authenticated using((select tarepair_private.is_admin()) or exists(select 1 from public.reports r where r.id=report_id and r.reporter_id=(select auth.uid())));
create policy notifications_read on public.notifications for select to authenticated using(recipient_id=(select auth.uid()));
create policy notifications_mark on public.notifications for update to authenticated using(recipient_id=(select auth.uid())) with check(recipient_id=(select auth.uid()));

insert into storage.buckets(id,name,public,file_size_limit,allowed_mime_types) values('tarepair-media','tarepair-media',false,5242880,array['image/jpeg','image/png','image/webp']) on conflict(id) do update set public=false,file_size_limit=5242880,allowed_mime_types=excluded.allowed_mime_types;
create policy tarepair_v2_read on storage.objects for select to authenticated using(bucket_id='tarepair-media' and (name like 'v2/reports/'||(select auth.uid())::text||'/%' or ((select tarepair_private.is_admin()) and name like 'v2/%') or exists(select 1 from public.reports r where r.reporter_id=(select auth.uid()) and (r.image_path=name or r.completion_image_path=name))));
create policy tarepair_v2_upload on storage.objects for insert to authenticated with check(bucket_id='tarepair-media' and (name like 'v2/reports/'||(select auth.uid())::text||'/%' or ((select tarepair_private.is_admin()) and name like 'v2/completion/'||(select auth.uid())::text||'/%')));
create policy tarepair_v2_remove_unattached on storage.objects for delete to authenticated using(bucket_id='tarepair-media' and (name like 'v2/reports/'||(select auth.uid())::text||'/%' or ((select tarepair_private.is_admin()) and name like 'v2/completion/'||(select auth.uid())::text||'/%')) and not exists(select 1 from public.reports r where r.image_path=name or r.completion_image_path=name));

create function public.assign_maintenance(p_report uuid,p_team uuid,p_priority text,p_date date,p_remarks text,p_expected timestamptz,p_reason text default '') returns void language plpgsql security definer set search_path='' as $$
declare r public.reports%rowtype; a public.maintenance_assignments%rowtype; action text; old_data jsonb; new_data jsonb;
begin
 if not tarepair_private.is_admin() then raise exception 'Administrator required' using errcode='42501'; end if;
 select * into r from public.reports where id=p_report for update;
 if not found or r.status not in ('Pending','In Progress') or r.updated_at is distinct from p_expected then raise exception 'Report changed; refresh and retry'; end if;
 if p_priority is null or p_priority not in ('Low','Medium','High','Urgent') or p_date is null or p_remarks is null or length(p_remarks)>1000 or not exists(select 1 from public.maintenance_teams where id=p_team and active) then raise exception 'Invalid assignment'; end if;
 select * into a from public.maintenance_assignments where report_id=p_report;
 if r.status='Pending' then
  if p_date < (now() at time zone 'Asia/Kuala_Lumpur')::date then raise exception 'Deadline is in the past'; end if;
  insert into public.maintenance_assignments(report_id,team_id,assigned_by,priority,target_date,remarks) values(p_report,p_team,auth.uid(),p_priority,p_date,p_remarks) returning to_jsonb(maintenance_assignments) into new_data;
  action='Maintenance Assigned';
 else
  if a.id is null then raise exception 'Missing assignment'; end if;
  if p_date < (now() at time zone 'Asia/Kuala_Lumpur')::date and p_date is distinct from a.target_date then raise exception 'Deadline is in the past'; end if;
  old_data=to_jsonb(a);
  if a.team_id<>p_team then
   if length(trim(coalesce(p_reason,''))) not between 3 and 1000 then raise exception 'Reassignment reason required'; end if;
   action='Maintenance Reassigned';
  else action='Assignment Updated'; end if;
  if (a.team_id,a.priority,a.target_date,a.remarks) is not distinct from (p_team,p_priority,p_date,p_remarks) then raise exception 'No changes'; end if;
  update public.maintenance_assignments set team_id=p_team,priority=p_priority,target_date=p_date,remarks=p_remarks,updated_at=clock_timestamp() where report_id=p_report returning to_jsonb(maintenance_assignments) into new_data;
 end if;
 update public.reports set status='In Progress',updated_at=clock_timestamp() where id=p_report;
 insert into public.report_activity(report_id,actor_id,activity_type,previous_status,new_status,description,remarks,changes) values(p_report,auth.uid(),action,r.status,'In Progress',action,case when action='Maintenance Reassigned' then p_reason else p_remarks end,jsonb_build_object('previous',old_data,'current',new_data));
 insert into public.notifications(recipient_id,report_id,title,message) values(r.reporter_id,p_report,action,r.reference||': '||action);
end $$;
create function public.update_report_status(p_report uuid,p_resolve boolean,p_remarks text,p_image text,p_expected timestamptz) returns void language plpgsql security definer set search_path='' as $$
declare r public.reports%rowtype; action text;
begin
 if not tarepair_private.is_admin() then raise exception 'Administrator required' using errcode='42501'; end if;
 select * into r from public.reports where id=p_report for update;
 if not found or r.status<>'In Progress' or r.updated_at is distinct from p_expected then raise exception 'Report changed; refresh and retry'; end if;
 if p_resolve is null or length(trim(coalesce(p_remarks,''))) not between 3 and 1000 then raise exception 'Meaningful remarks required'; end if;
 if p_image is not null and (not p_resolve or p_image not like 'v2/completion/'||auth.uid()::text||'/%' or not exists(select 1 from storage.objects where bucket_id='tarepair-media' and name=p_image)) then raise exception 'Invalid completion evidence'; end if;
 action=case when p_resolve then 'Report Resolved' else 'Progress Updated' end;
 update public.reports set status=case when p_resolve then 'Resolved' else 'In Progress' end,updated_at=clock_timestamp(),resolved_at=case when p_resolve then clock_timestamp() end,resolved_by=case when p_resolve then auth.uid() end,completion_remarks=case when p_resolve then trim(p_remarks) end,completion_image_path=case when p_resolve then p_image end where id=p_report;
 insert into public.report_activity(report_id,actor_id,activity_type,previous_status,new_status,description,remarks) values(p_report,auth.uid(),action,r.status,case when p_resolve then 'Resolved' else r.status end,action,trim(p_remarks));
 insert into public.notifications(recipient_id,report_id,title,message) values(r.reporter_id,p_report,action,r.reference||': '||action);
end $$;
revoke all on function public.assign_maintenance(uuid,uuid,text,date,text,timestamptz,text),public.update_report_status(uuid,boolean,text,text,timestamptz) from public,anon,authenticated;
grant execute on function public.assign_maintenance(uuid,uuid,text,date,text,timestamptz,text),public.update_report_status(uuid,boolean,text,text,timestamptz) to authenticated;

create view public.admin_report_list with (security_invoker=true) as select r.*,p.full_name as reporter_name,p.student_id,p.faculty,a.team_id,t.name as team_name,a.priority,a.target_date,a.remarks as assignment_remarks,a.assigned_at,a.assigned_by,ap.full_name as assigned_by_name,rp.full_name as resolved_by_name,case a.priority when 'Urgent' then 4 when 'High' then 3 when 'Medium' then 2 when 'Low' then 1 else 0 end as priority_rank,(r.status='In Progress' and a.target_date<(now() at time zone 'Asia/Kuala_Lumpur')::date) as overdue from public.reports r join public.profiles p on p.id=r.reporter_id left join public.maintenance_assignments a on a.report_id=r.id left join public.maintenance_teams t on t.id=a.team_id left join public.profiles ap on ap.id=a.assigned_by left join public.profiles rp on rp.id=r.resolved_by where tarepair_private.is_admin();
revoke all on public.admin_report_list from public,anon,authenticated;
grant select on public.admin_report_list to authenticated;
create function public.get_admin_dashboard_statistics() returns jsonb language sql stable security invoker set search_path='' as $$
 select case when tarepair_private.is_admin() then jsonb_build_object('total',count(*),'pending',count(*) filter(where status='Pending'),'in_progress',count(*) filter(where status='In Progress'),'resolved',count(*) filter(where status='Resolved'),'overdue',count(*) filter(where overdue),'urgent',count(*) filter(where status='In Progress' and priority='Urgent'),'average_hours',avg(extract(epoch from resolved_at-created_at)/3600) filter(where status='Resolved')) else null end from public.admin_report_list;
$$;
create function public.get_maintenance_team_workload() returns table(id uuid,name text,active_count bigint,overdue_count bigint) language sql stable security invoker set search_path='' as $$
 select t.id,t.name,count(r.id) filter(where r.status='In Progress'),count(r.id) filter(where r.overdue) from public.maintenance_teams t left join public.admin_report_list r on r.team_id=t.id where t.active and tarepair_private.is_admin() group by t.id,t.name order by t.name;
$$;
revoke all on function public.get_admin_dashboard_statistics(),public.get_maintenance_team_workload() from public,anon,authenticated;
grant execute on function public.get_admin_dashboard_statistics(),public.get_maintenance_team_workload() to authenticated;
