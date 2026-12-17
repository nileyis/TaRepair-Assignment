-- Confirmed duplicate groups: admin-only metadata, existing report history retained.
create table tarepair_private.linked_report_members (
  report_id uuid primary key references public.reports(id) on delete cascade,
  group_id uuid not null
);
create index linked_report_members_group_idx
  on tarepair_private.linked_report_members(group_id);
alter table tarepair_private.linked_report_members enable row level security;
revoke all on table tarepair_private.linked_report_members from public, anon, authenticated;

create function public.linked_report_ids(p_report uuid)
returns jsonb
language plpgsql stable security definer set search_path = ''
as $$
declare result jsonb;
begin
  if not tarepair_private.is_admin() then
    raise exception 'Administrator required' using errcode = '42501';
  end if;
  select coalesce(jsonb_agg(member.report_id order by member.report_id), '[]'::jsonb)
    into result
    from tarepair_private.linked_report_members anchor
    join tarepair_private.linked_report_members member on member.group_id = anchor.group_id
    where anchor.report_id = p_report;
  return result;
end;
$$;

create function public.link_and_assign_reports(
  p_versions jsonb, p_team uuid, p_priority text, p_date date
) returns void
language plpgsql security definer set search_path = ''
as $$
declare
  r public.reports%rowtype;
  group_key uuid := gen_random_uuid();
  member_count integer;
  seen_count integer := 0;
  first_location text;
  first_category text;
  normalized_location text;
  normalized_category text;
begin
  if not tarepair_private.is_admin() then
    raise exception 'Administrator required' using errcode = '42501';
  end if;
  if p_versions is null or jsonb_typeof(p_versions) <> 'object' then
    raise exception 'Invalid report versions';
  end if;
  select count(*) into member_count from jsonb_object_keys(p_versions);
  if member_count not between 2 and 20 then
    raise exception 'Link between 2 and 20 pending reports';
  end if;
  -- Acquire locks in a consistent order. Original assignment RPC checks
  -- active department, deadline, priority, administrator and version again.
  for r in
    select report.* from public.reports report
    where report.id in (select key::uuid from jsonb_object_keys(p_versions) k(key))
    order by report.id for update
  loop
    if r.status <> 'Pending' or r.updated_at is distinct from
        (p_versions ->> r.id::text)::timestamptz
      or exists (select 1 from tarepair_private.linked_report_members
                 where report_id = r.id) then
      raise exception 'Report changed or already linked; refresh';
    end if;
    normalized_location := lower(regexp_replace(btrim(r.location), '\s+', ' ', 'g'));
    normalized_category := lower(btrim(r.category));
    if normalized_location is null or normalized_location = '' then
      raise exception 'Location required';
    end if;
    if seen_count = 0 then
      first_location := normalized_location;
      first_category := normalized_category;
    elsif normalized_location is distinct from first_location
      or normalized_category is distinct from first_category then
      raise exception 'Reports must share location and category';
    end if;
    seen_count := seen_count + 1;
  end loop;
  if seen_count <> member_count then
    raise exception 'Report selection changed';
  end if;
  if not exists (select 1 from public.maintenance_teams
      where id = p_team and active and lower(btrim(name)) = first_category) then
    raise exception 'Matching active department required';
  end if;
  for r in
    select report.* from public.reports report
    where report.id in (select key::uuid from jsonb_object_keys(p_versions) k(key))
    order by report.id
  loop
    perform public.assign_maintenance(
      r.id, p_team, p_priority, p_date,
      'Administrator confirmed same physical issue and linked maintenance reports.',
      r.updated_at, ''
    );
    insert into tarepair_private.linked_report_members(report_id, group_id)
      values (r.id, group_key);
  end loop;
end;
$$;

create function public.update_linked_reports(
  p_report uuid, p_resolve boolean, p_remarks text, p_image text, p_versions jsonb
) returns void
language plpgsql security definer set search_path = ''
as $$
declare
  group_key uuid;
  r public.reports%rowtype;
  expected_count integer;
  seen_count integer := 0;
  anchor_active boolean := false;
begin
  if not tarepair_private.is_admin() then
    raise exception 'Administrator required' using errcode = '42501';
  end if;
  if p_versions is null or jsonb_typeof(p_versions) <> 'object' then
    raise exception 'Invalid report versions';
  end if;
  select group_id into group_key
    from tarepair_private.linked_report_members where report_id = p_report;
  if group_key is null then raise exception 'Group no longer exists'; end if;
  select count(*) into expected_count from jsonb_object_keys(p_versions);
  if expected_count not between 1 and 20 then
    raise exception 'Invalid group selection';
  end if;
  for r in
    select report.* from public.reports report
    join tarepair_private.linked_report_members member on member.report_id = report.id
    where member.group_id = group_key
    order by report.id for update of report
  loop
    if r.status = 'Resolved' then continue; end if;
    if r.status <> 'In Progress' or r.updated_at is distinct from
       (p_versions ->> r.id::text)::timestamptz then
      raise exception 'Linked report changed; refresh';
    end if;
    if r.id = p_report then anchor_active := true; end if;
    seen_count := seen_count + 1;
  end loop;
  if seen_count <> expected_count or not anchor_active then
    raise exception 'Group membership or status changed; refresh';
  end if;
  for r in
    select report.* from public.reports report
    join tarepair_private.linked_report_members member on member.report_id = report.id
    where member.group_id = group_key and report.status = 'In Progress'
    order by report.id
  loop
    perform public.update_report_status(
      r.id, p_resolve, p_remarks, p_image, r.updated_at
    );
  end loop;
end;
$$;

revoke all on function public.linked_report_ids(uuid) from public, anon, authenticated;
revoke all on function public.link_and_assign_reports(jsonb, uuid, text, date) from public, anon, authenticated;
revoke all on function public.update_linked_reports(uuid, boolean, text, text, jsonb) from public, anon, authenticated;
grant execute on function public.linked_report_ids(uuid) to authenticated;
grant execute on function public.link_and_assign_reports(jsonb, uuid, text, date) to authenticated;
grant execute on function public.update_linked_reports(uuid, boolean, text, text, jsonb) to authenticated;
