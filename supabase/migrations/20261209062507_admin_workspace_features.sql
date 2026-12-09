-- Allow administrators to maintain team names and descriptions. Team ownership,
-- activation and deletion remain governed by the existing workflow.
alter table public.maintenance_teams
  add constraint maintenance_team_name_length
    check (char_length(btrim(name)) between 1 and 80),
  add constraint maintenance_team_description_length
    check (char_length(description) <= 320);

grant insert (name, description), update (name, description)
on public.maintenance_teams to authenticated;

create policy teams_create on public.maintenance_teams
  for insert to authenticated with check ((select tarepair_private.is_admin()) and active);

create policy teams_edit on public.maintenance_teams
  for update to authenticated
  using ((select tarepair_private.is_admin()))
  with check ((select tarepair_private.is_admin()));

create function public.get_admin_team_directory()
returns table (
  id uuid, name text, description text, active_count bigint,
  due_soon_count bigint, overdue_count bigint
)
language sql stable security invoker set search_path = ''
as $$
  select team.id, team.name, team.description,
    count(*) filter (where report.status = 'In Progress'),
    count(*) filter (
      where report.status = 'In Progress'
        and assignment.target_date between
          (now() at time zone 'Asia/Kuala_Lumpur')::date
          and (now() at time zone 'Asia/Kuala_Lumpur')::date + 3
    ),
    count(*) filter (
      where report.status = 'In Progress'
        and assignment.target_date < (now() at time zone 'Asia/Kuala_Lumpur')::date
    )
  from public.maintenance_teams team
  left join public.maintenance_assignments assignment on assignment.team_id = team.id
  left join public.reports report on report.id = assignment.report_id
  where team.active and (select tarepair_private.is_admin())
  group by team.id
  order by team.name;
$$;

create function public.get_admin_workspace_insights(window_days integer)
returns jsonb
language sql stable security invoker set search_path = ''
as $$
  with bounds as (
    select (now() at time zone 'Asia/Kuala_Lumpur')::date as last_day,
      (now() at time zone 'Asia/Kuala_Lumpur')::date
        - (greatest(1, least(coalesce(window_days, 30), 90)) - 1) as first_day
  ),
  periods as (
    select first_day + offset_day as day
    from bounds, generate_series(0, last_day - first_day) as offset_day
  ),
  received as (
    select report.id, report.category, report.status,
      (report.created_at at time zone 'Asia/Kuala_Lumpur')::date as day
    from public.reports report, bounds
    where report.created_at >= first_day::timestamp at time zone 'Asia/Kuala_Lumpur'
      and report.created_at < (last_day + 1)::timestamp at time zone 'Asia/Kuala_Lumpur'
      and (select tarepair_private.is_admin())
  ),
  completed as (
    select (report.resolved_at at time zone 'Asia/Kuala_Lumpur')::date as day,
      extract(epoch from (report.resolved_at - report.created_at)) / 3600 as hours
    from public.reports report, bounds
    where report.resolved_at >= first_day::timestamp at time zone 'Asia/Kuala_Lumpur'
      and report.resolved_at < (last_day + 1)::timestamp at time zone 'Asia/Kuala_Lumpur'
      and (select tarepair_private.is_admin())
  ),
  received_daily as (select day, count(*) as total from received group by day),
  completed_daily as (select day, count(*) as total from completed group by day),
  categories as (
    select category, count(*) as received_count,
      count(*) filter (where status <> 'Resolved') as open_count
    from received group by category
  )
  select case when (select tarepair_private.is_admin()) then jsonb_build_object(
    'received', (select count(*) from received),
    'resolved', (select count(*) from completed),
    'median_resolution_hours', (select percentile_cont(0.5) within group (order by hours) from completed),
    'daily', (
      select jsonb_agg(jsonb_build_object(
        'day', periods.day, 'received', coalesce(received_daily.total, 0),
        'resolved', coalesce(completed_daily.total, 0)
      ) order by periods.day)
      from periods
      left join received_daily using (day)
      left join completed_daily using (day)
    ),
    'categories', coalesce((
      select jsonb_agg(to_jsonb(categories) order by received_count desc, category)
      from categories
    ), '[]'::jsonb)
  ) end;
$$;

revoke all on function public.get_admin_team_directory(),
  public.get_admin_workspace_insights(integer) from public, anon, authenticated;
grant execute on function public.get_admin_team_directory(),
  public.get_admin_workspace_insights(integer) to authenticated;

create index report_activity_feed_idx on public.report_activity (created_at desc, id desc);
create index reports_resolution_date_idx on public.reports (resolved_at) where resolved_at is not null;

