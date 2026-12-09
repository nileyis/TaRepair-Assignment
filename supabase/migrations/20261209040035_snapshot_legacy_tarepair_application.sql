-- Fresh projects have no legacy tables to archive.
do $snapshot$
begin
  if to_regclass('public.profiles') is null
    and to_regclass('public.reports') is null
    and to_regclass('public.maintenance_teams') is null
    and to_regclass('public.maintenance_assignments') is null
    and to_regclass('public.report_activity') is null
    and to_regclass('public.notifications') is null then
    return;
  end if;
create schema tarepair_legacy_backup_20261209;
revoke all on schema tarepair_legacy_backup_20261209 from public, anon, authenticated, service_role;
create table tarepair_legacy_backup_20261209.profiles as select * from public.profiles;
create table tarepair_legacy_backup_20261209.maintenance_teams as select * from public.maintenance_teams;
create table tarepair_legacy_backup_20261209.reports as select * from public.reports;
create table tarepair_legacy_backup_20261209.maintenance_assignments as select * from public.maintenance_assignments;
create table tarepair_legacy_backup_20261209.report_activity as select * from public.report_activity;
create table tarepair_legacy_backup_20261209.notifications as select * from public.notifications;
create table tarepair_legacy_backup_20261209.schema_manifest as
select now() as backed_up_at,
jsonb_build_object(
'columns',(select jsonb_agg(to_jsonb(c) order by table_name,ordinal_position) from information_schema.columns c where table_schema='public'),
'constraints',(select jsonb_agg(jsonb_build_object('table',conrelid::regclass::text,'name',conname,'definition',pg_get_constraintdef(oid))) from pg_constraint where connamespace='public'::regnamespace),
'indexes',(select jsonb_agg(to_jsonb(i)) from pg_indexes i where schemaname='public'),
'policies',(select jsonb_agg(to_jsonb(p)) from pg_policies p where schemaname='public' or (schemaname='storage' and policyname like 'tarepair%')),
'functions',(select jsonb_agg(jsonb_build_object('signature',p.oid::regprocedure::text,'definition',pg_get_functiondef(p.oid),'acl',p.proacl)) from pg_proc p join pg_namespace n on n.oid=p.pronamespace where n.nspname='public' and p.prokind='f' and not exists(select 1 from pg_depend d where d.classid='pg_proc'::regclass and d.objid=p.oid and d.deptype='e')),
'views',(select jsonb_agg(to_jsonb(v)) from pg_views v where schemaname='public'),
'triggers',(select jsonb_agg(jsonb_build_object('schema',n.nspname,'table',c.relname,'name',t.tgname,'definition',pg_get_triggerdef(t.oid))) from pg_trigger t join pg_class c on c.oid=t.tgrelid join pg_namespace n on n.oid=c.relnamespace where not t.tgisinternal and (n.nspname='public' or (n.nspname='auth' and c.relname='users' and t.tgname='on_auth_user_created'))),
'sequences',(select jsonb_agg(to_jsonb(s)) from pg_sequences s where schemaname='public'),
'grants',(select jsonb_agg(to_jsonb(g)) from information_schema.table_privileges g where table_schema='public'),
'realtime',(select jsonb_agg(to_jsonb(p)) from pg_publication_tables p where schemaname='public'),
'bucket_metadata',(select jsonb_agg(to_jsonb(b)) from storage.buckets b where id='tarepair-media'),
'storage_object_metadata',(select jsonb_agg(to_jsonb(o)) from storage.objects o where bucket_id='tarepair-media'),
'auth_account_count',(select count(*) from auth.users)
) as manifest;
alter table tarepair_legacy_backup_20261209.profiles enable row level security;
alter table tarepair_legacy_backup_20261209.maintenance_teams enable row level security;
alter table tarepair_legacy_backup_20261209.reports enable row level security;
alter table tarepair_legacy_backup_20261209.maintenance_assignments enable row level security;
alter table tarepair_legacy_backup_20261209.report_activity enable row level security;
alter table tarepair_legacy_backup_20261209.notifications enable row level security;
alter table tarepair_legacy_backup_20261209.schema_manifest enable row level security;
revoke all on all tables in schema tarepair_legacy_backup_20261209 from public, anon, authenticated, service_role;
end;
$snapshot$;
