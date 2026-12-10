alter table public.reports
  add column is_safety_risk boolean not null default false,
  add column blocks_room_use boolean not null default false,
  add column is_getting_worse boolean not null default false,
  add column suggested_priority text check (suggested_priority in ('Low', 'Medium', 'High', 'Urgent')),
  add column latitude double precision check (latitude between -90 and 90),
  add column longitude double precision check (longitude between -180 and 180),
  add constraint report_coordinates_pair check ((latitude is null) = (longitude is null));

grant insert (is_safety_risk, blocks_room_use, is_getting_worse, suggested_priority, latitude, longitude)
on public.reports to authenticated;

create table public.report_confirmations (
  report_id uuid not null references public.reports(id) on delete cascade,
  user_id uuid not null references public.profiles(id) on delete cascade,
  created_at timestamptz not null default now(),
  primary key (report_id, user_id)
);
create index report_confirmations_user_idx on public.report_confirmations(user_id);
alter table public.report_confirmations enable row level security;
grant select on public.report_confirmations to authenticated;
create policy confirmations_read on public.report_confirmations
  for select to authenticated
  using (user_id = (select auth.uid()) or (select tarepair_private.is_admin()));

create function public.get_community_reports()
returns table (
  id uuid, reference text, title text, description text, category text, location text,
  status text, created_at timestamptz, confirmations bigint, confirmed_by_me boolean, is_mine boolean
)
language sql stable security definer set search_path = ''
as $$
  select r.id, r.reference, r.title, r.description, r.category, r.location, r.status, r.created_at,
    (select count(*) from public.report_confirmations c where c.report_id = r.id),
    exists (select 1 from public.report_confirmations c where c.report_id = r.id and c.user_id = auth.uid()),
    r.reporter_id = auth.uid()
  from public.reports r
  where auth.uid() is not null and r.status <> 'Resolved'
  order by r.created_at desc
  limit 200;
$$;

create function public.confirm_report(target_report uuid)
returns bigint
language plpgsql security definer set search_path = ''
as $$
declare
  me uuid := auth.uid();
begin
  if me is null then
    raise exception 'Sign-in required';
  end if;
  if not exists (
    select 1 from public.reports
    where id = target_report and status <> 'Resolved' and reporter_id <> me
  ) then
    raise exception 'This report cannot be confirmed';
  end if;
  insert into public.report_confirmations (report_id, user_id)
  values (target_report, me)
  on conflict do nothing;
  return (select count(*) from public.report_confirmations where report_id = target_report);
end;
$$;

revoke all on function public.get_community_reports(), public.confirm_report(uuid) from public, anon;
grant execute on function public.get_community_reports(), public.confirm_report(uuid) to authenticated;

create view public.report_priority_hints with (security_invoker = true) as
  select r.id as report_id,
    r.suggested_priority,
    count(c.user_id) as confirmations,
    (array['Low', 'Medium', 'High', 'Urgent'])[
      least(4,
        coalesce(array_position(array['Low', 'Medium', 'High', 'Urgent'], r.suggested_priority), 1)
        + case when count(c.user_id) >= 5 then 1 else 0 end
        + case when r.status = 'Pending' and r.created_at < now() - interval '3 days' then 1 else 0 end)
    ] as hinted_priority
  from public.reports r
  left join public.report_confirmations c on c.report_id = r.id
  where (select tarepair_private.is_admin())
  group by r.id;

grant select on public.report_priority_hints to authenticated;
