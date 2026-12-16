alter table public.reports alter column reporter_id drop not null;
alter table public.reports drop constraint reports_reporter_id_fkey;
alter table public.reports add constraint reports_reporter_id_fkey foreign key (reporter_id) references public.profiles(id) on delete set null;
alter table public.report_activity alter column actor_id drop not null;
alter table public.report_activity drop constraint report_activity_actor_id_fkey;
alter table public.report_activity add constraint report_activity_actor_id_fkey foreign key (actor_id) references public.profiles(id) on delete set null;

create table tarepair_private.account_deletion_jobs (
 user_id uuid primary key references auth.users(id) on delete cascade,
 token uuid not null default gen_random_uuid(),
 expires_at timestamptz not null
);
alter table tarepair_private.account_deletion_jobs enable row level security;
revoke all on tarepair_private.account_deletion_jobs from public, anon, authenticated;

create function tarepair_private.can_access_account() returns boolean
language sql stable security definer set search_path='' as $$
 select auth.uid() is not null and exists(select 1 from auth.users where id=auth.uid())
 and not exists(select 1 from tarepair_private.account_deletion_jobs where user_id=auth.uid() and expires_at>now());
$$;
revoke all on function tarepair_private.can_access_account() from public, anon;
grant execute on function tarepair_private.can_access_account() to authenticated;

do $$
declare t record;
begin
 for t in select distinct schemaname,tablename from pg_policies
 where schemaname in ('public','storage') and 'authenticated' = any(roles)
 loop
 execute format('create policy live_account_required on %I.%I as restrictive for all to authenticated using ((select tarepair_private.can_access_account())) with check ((select tarepair_private.can_access_account()))',t.schemaname,t.tablename);
 end loop;
end $$;

create function tarepair_private.check_deletion_job(p_user uuid,p_token uuid) returns void
language plpgsql security definer set search_path='' as $$
begin
 if not exists(select 1 from tarepair_private.account_deletion_jobs where user_id=p_user and token=p_token and expires_at>now()) then
 raise exception 'Deletion session expired'; end if;
 if not exists(select 1 from public.profiles where id=p_user and role='student' and is_active) then
 raise exception 'Only active student accounts can be deleted'; end if;
end $$;
revoke all on function tarepair_private.check_deletion_job(uuid,uuid) from public, anon, authenticated;

create function tarepair_private.deletion_objects(p_user uuid) returns table(bucket_id text,name text,destination text)
language sql stable security definer set search_path='' as $$
 select o.bucket_id,o.name,case when o.bucket_id='tarepair-media' and exists(
 select 1 from public.reports r where r.image_path=o.name or r.completion_image_path=o.name)
 then 'v2/retained/'||md5(o.bucket_id||':'||o.name) end
 from storage.objects o
 where o.owner_id=p_user::text or o.owner=p_user
 or (o.bucket_id='avatars' and o.name like p_user::text||'/%')
 or (o.bucket_id='tarepair-media' and o.name like 'v2/reports/'||p_user::text||'/%');
$$;
revoke all on function tarepair_private.deletion_objects(uuid) from public, anon, authenticated;

create function public.begin_student_account_deletion(p_user uuid) returns jsonb
language plpgsql security definer set search_path='' as $$
declare v_token uuid; v_role text; v_active boolean;
begin
 select role,is_active into v_role,v_active from public.profiles where id=p_user for update;
 if v_role is distinct from 'student' or v_active is distinct from true then
 raise exception 'Only active student accounts can be deleted'; end if;
 if exists(select 1 from public.maintenance_assignments where assigned_by=p_user)
 or exists(select 1 from public.reports where resolved_by=p_user) then
 raise exception 'Account has historical administrator responsibilities'; end if;
 if exists(select 1 from tarepair_private.deletion_objects(p_user) where bucket_id not in ('avatars','tarepair-media')) then
 raise exception 'Unexpected storage ownership'; end if;
 delete from tarepair_private.account_deletion_jobs where user_id=p_user and expires_at<=now();
 insert into tarepair_private.account_deletion_jobs(user_id,expires_at) values(p_user,now()+interval '10 minutes') returning token into v_token;
 return jsonb_build_object('token',v_token,'objects',coalesce((select jsonb_agg(to_jsonb(obj)) from tarepair_private.deletion_objects(p_user) obj),'[]'::jsonb));
end $$;

create function public.relink_student_account_media(p_user uuid,p_token uuid) returns jsonb
language plpgsql security definer set search_path='' as $$
declare o record;
begin
 perform tarepair_private.check_deletion_job(p_user,p_token);
 for o in select * from tarepair_private.deletion_objects(p_user) where destination is not null loop
 if not exists(select 1 from storage.objects s where s.bucket_id=o.bucket_id and s.name=o.destination and s.owner_id is null and s.owner is null) then
 raise exception 'Retained evidence copy missing'; end if;
 update public.reports set image_path=o.destination,updated_at=clock_timestamp() where image_path=o.name;
 update public.reports set completion_image_path=o.destination,updated_at=clock_timestamp() where completion_image_path=o.name;
 end loop;
 return coalesce((select jsonb_agg(to_jsonb(obj)) from tarepair_private.deletion_objects(p_user) obj),'[]'::jsonb);
end $$;

create function public.finish_student_account_deletion(p_user uuid,p_token uuid) returns void
language plpgsql security definer set search_path='' as $$
begin
 perform 1 from public.profiles where id=p_user for update;
 perform tarepair_private.check_deletion_job(p_user,p_token);
 if exists(select 1 from tarepair_private.deletion_objects(p_user)) then raise exception 'Account storage cleanup incomplete'; end if;
 if exists(select 1 from public.maintenance_assignments where assigned_by=p_user)
 or exists(select 1 from public.reports where resolved_by=p_user) then
 raise exception 'Account has historical administrator responsibilities'; end if;
 delete from auth.users where id=p_user;
 if not found then raise exception 'Account no longer exists'; end if;
end $$;

create function public.release_student_account_deletion(p_user uuid,p_token uuid) returns void
language sql security definer set search_path='' as $$
 delete from tarepair_private.account_deletion_jobs where user_id=p_user and token=p_token;
$$;

revoke all on function public.begin_student_account_deletion(uuid), public.relink_student_account_media(uuid,uuid), public.finish_student_account_deletion(uuid,uuid), public.release_student_account_deletion(uuid,uuid) from public, anon, authenticated;
grant execute on function public.begin_student_account_deletion(uuid), public.relink_student_account_media(uuid,uuid), public.finish_student_account_deletion(uuid,uuid), public.release_student_account_deletion(uuid,uuid) to service_role;

create or replace view public.admin_report_list with (security_invoker=true) as
 SELECT r.id,
    r.reference,
    r.reporter_id,
    r.title,
    r.description,
    r.location,
    r.category,
    r.image_path,
    r.status,
    r.created_at,
    r.updated_at,
    r.resolved_at,
    r.resolved_by,
    r.completion_remarks,
    r.completion_image_path,
    COALESCE(p.full_name, 'Deleted student'::text) AS reporter_name,
    p.student_id,
    p.faculty,
    a.team_id,
    t.name AS team_name,
    a.priority,
    a.target_date,
    a.remarks AS assignment_remarks,
    a.assigned_at,
    a.assigned_by,
    ap.full_name AS assigned_by_name,
    rp.full_name AS resolved_by_name,
        CASE a.priority
            WHEN 'Urgent'::text THEN 4
            WHEN 'High'::text THEN 3
            WHEN 'Medium'::text THEN 2
            WHEN 'Low'::text THEN 1
            ELSE 0
        END AS priority_rank,
    r.status = 'In Progress'::text AND a.target_date < (now() AT TIME ZONE 'Asia/Kuala_Lumpur'::text)::date AS overdue
   FROM reports r
     LEFT JOIN profiles p ON p.id = r.reporter_id
     LEFT JOIN maintenance_assignments a ON a.report_id = r.id
     LEFT JOIN maintenance_teams t ON t.id = a.team_id
     LEFT JOIN profiles ap ON ap.id = a.assigned_by
     LEFT JOIN profiles rp ON rp.id = r.resolved_by
  WHERE tarepair_private.is_admin();

CREATE OR REPLACE FUNCTION public.assign_maintenance(p_report uuid, p_team uuid, p_priority text, p_date date, p_remarks text, p_expected timestamp with time zone, p_reason text DEFAULT ''::text)
 RETURNS void
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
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
 if r.reporter_id is not null then insert into public.notifications(recipient_id,report_id,title,message) values(r.reporter_id,p_report,action,r.reference||': '||action); end if;
end $function$;

CREATE OR REPLACE FUNCTION public.confirm_report(target_report uuid)
 RETURNS bigint
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare
  me uuid := auth.uid();
begin
  if not tarepair_private.can_access_account() then
    raise exception 'Sign-in required';
  end if;
  if not exists (
    select 1 from public.reports
    where id = target_report and status <> 'Resolved' and reporter_id is distinct from me
  ) then
    raise exception 'This report cannot be confirmed';
  end if;
  insert into public.report_confirmations (report_id, user_id)
  values (target_report, me)
  on conflict do nothing;
  return (select count(*) from public.report_confirmations where report_id = target_report);
end;
$function$;

CREATE OR REPLACE FUNCTION public.get_community_reports()
 RETURNS TABLE(id uuid, reference text, title text, description text, category text, location text, status text, created_at timestamp with time zone, confirmations bigint, confirmed_by_me boolean, is_mine boolean)
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO ''
AS $function$
  select r.id, r.reference, r.title, r.description, r.category, r.location, r.status, r.created_at,
    (select count(*) from public.report_confirmations c where c.report_id = r.id),
    exists (select 1 from public.report_confirmations c where c.report_id = r.id and c.user_id = auth.uid()),
    coalesce(r.reporter_id = auth.uid(),false)
  from public.reports r
  where tarepair_private.can_access_account() and r.status <> 'Resolved'
  order by r.created_at desc
  limit 200;
$function$;

CREATE OR REPLACE FUNCTION public.record_login_success()
 RETURNS void
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
begin
  if not tarepair_private.can_access_account() then
    return;
  end if;
  insert into public.account_security (user_id, last_login_at) values (auth.uid(), now())
  on conflict (user_id) do update set
    failed_attempts = 0, locked_until = null, last_login_at = now(), updated_at = now();
end;
$function$;

CREATE OR REPLACE FUNCTION public.record_password_change()
 RETURNS void
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
begin
  if not tarepair_private.can_access_account() then
    return;
  end if;
  insert into public.account_security (user_id, last_password_change) values (auth.uid(), now())
  on conflict (user_id) do update set last_password_change = now(), updated_at = now();
end;
$function$;

CREATE OR REPLACE FUNCTION public.update_report_status(p_report uuid, p_resolve boolean, p_remarks text, p_image text, p_expected timestamp with time zone)
 RETURNS void
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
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
 if r.reporter_id is not null then insert into public.notifications(recipient_id,report_id,title,message) values(r.reporter_id,p_report,action,r.reference||': '||action); end if;
end $function$;

drop policy deletion_request on public.account_deletion_requests;
revoke insert on public.account_deletion_requests from authenticated;
