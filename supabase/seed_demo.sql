do $$
declare
 v_students uuid[];
 v_student uuid;
 v_created_at timestamptz;
 v_admin uuid;
 v_id uuid;
 v_version timestamptz;
 v_team uuid;
 v_today date := (now() at time zone 'Asia/Kuala_Lumpur')::date;
 v_item record;
begin
 select array_agg(p.id order by p.id) into v_students
 from public.profiles p join auth.users u on u.id=p.id
 where p.role='student'
   and lower(split_part(u.email, '@', 2)) ~ '^(example[.](com|org|net)|[^@]+[.](test|invalid))$';
 select id into v_admin from public.profiles where role='admin' order by id limit 1;
 if v_students is null or v_admin is null then raise exception 'A reserved-domain student and an authorized admin are required'; end if;
 for v_item in select * from (values
 ('DEMO-01','Projector unavailable','Facilities','Teaching room A','Pending','Medium',3),
 ('DEMO-02','Water leak near sink','Plumbing','Laboratory B','Pending','Medium',1),
 ('DEMO-03','Lighting fault','Electrical','Corridor C','In Progress','Urgent',1),
 ('DEMO-04','Damaged desk','Facilities','Tutorial room D','In Progress','High',-2),
 ('DEMO-05','Waste bin replacement','Cleaning','Common area E','Resolved','Low',2),
 ('DEMO-06','Loose door handle','General Maintenance','Study area F','Resolved','Medium',2)
 ) as x(ref,title,category,location,status,priority,deadline_days)
 loop
  if exists(select 1 from public.reports where reference=v_item.ref) then continue; end if;
  v_student := v_students[1 + (right(v_item.ref, 2)::integer - 1) % cardinality(v_students)];
  v_created_at := now() - make_interval(days => right(v_item.ref, 2)::integer);
  insert into public.reports(reference,reporter_id,title,description,location,category,created_at)
  values(v_item.ref,v_student,'[DEMO] '||v_item.title,'Synthetic TARepair demonstration record. No actual maintenance incident is implied.',v_item.location,v_item.category,v_created_at)
  returning id,updated_at into v_id,v_version;
  update public.report_activity set created_at=v_created_at where report_id=v_id and activity_type='Report Submitted';
  if v_item.status<>'Pending' then
   select id into v_team from public.maintenance_teams where name=v_item.category and active;
   perform set_config('request.jwt.claim.sub',v_admin::text,true);
   perform set_config('request.jwt.claims',jsonb_build_object('sub',v_admin,'role','authenticated')::text,true);
   perform public.assign_maintenance(v_id,v_team,v_item.priority,v_today+greatest(v_item.deadline_days,0),'Synthetic demonstration assignment',v_version,'');
   if v_item.deadline_days<0 then
    update public.maintenance_assignments set target_date=v_today+v_item.deadline_days,assigned_at=now()-interval '3 days',updated_at=now()-interval '3 days' where report_id=v_id;
    update public.reports set created_at=now()-interval '4 days',updated_at=now()-interval '3 days' where id=v_id;
    update public.report_activity set created_at=case when activity_type='Report Submitted' then now()-interval '4 days' else now()-interval '3 days' end,changes=case when changes is not null then jsonb_set(changes,'{current,target_date}',to_jsonb(v_today+v_item.deadline_days)) else null end where report_id=v_id;
    update public.notifications set created_at=now()-interval '3 days' where report_id=v_id;
   end if;
   if v_item.status='Resolved' then
    select updated_at into v_version from public.reports where id=v_id;
    perform public.update_report_status(v_id,true,'Synthetic demonstration: maintenance completed and checked.',null,v_version);
   end if;
  end if;
 end loop;
end $$;
