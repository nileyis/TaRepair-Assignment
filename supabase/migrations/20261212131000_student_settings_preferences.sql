create table public.user_preferences (
  user_id uuid primary key references public.profiles(id) on delete cascade,
  notify_report_updates boolean not null default true,
  notify_announcements boolean not null default true,
  email_notifications boolean not null default true
);

alter table public.user_preferences enable row level security;
revoke all on public.user_preferences from public, anon, authenticated;
grant select, insert, update on public.user_preferences to authenticated;

create policy user_preferences_read on public.user_preferences
  for select to authenticated
  using (user_id = (select auth.uid()));

create policy user_preferences_insert on public.user_preferences
  for insert to authenticated
  with check (user_id = (select auth.uid()));

create policy user_preferences_update on public.user_preferences
  for update to authenticated
  using (user_id = (select auth.uid()))
  with check (user_id = (select auth.uid()));
