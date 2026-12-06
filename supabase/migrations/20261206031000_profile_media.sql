-- Dedicated ALTER only; requires Supabase Storage.
begin;
create table alter_private.profile_media(user_id uuid not null references alter_private.profiles(id) on delete cascade,slot smallint not null check(slot between 0 and 3),path text,revision integer not null default 1 check(revision>0),primary key(user_id,slot),unique(path),check(path is null or path ~ '^[0-9a-f-]{36}/[0-9a-f-]{36}\.jpg$'));
alter table alter_private.profile_media enable row level security;
revoke all on alter_private.profile_media from public,anon,authenticated;
insert into storage.buckets(id,name,public,file_size_limit,allowed_mime_types) values('alter-profile','alter-profile',false,1048576,array['image/jpeg']) on conflict(id) do nothing;
create function public.alter_media_can_read(object_name text) returns boolean language sql stable security definer set search_path='' as $$
select auth.uid() is not null and (split_part(object_name,'/',1)=auth.uid()::text or exists(select 1 from alter_private.profile_media m join alter_private.profiles p on p.id=m.user_id where m.path=object_name and p.discoverable and alter_private.allowed_pair(auth.uid(),p.id)));
$$;
create function public.alter_media_can_delete(object_name text) returns boolean language sql stable security definer set search_path='' as $$
select auth.uid() is not null and split_part(object_name,'/',1)=auth.uid()::text and not exists(select 1 from alter_private.profile_media where path=object_name);
$$;
revoke all on function public.alter_media_can_read(text),public.alter_media_can_delete(text) from public,anon;
grant execute on function public.alter_media_can_read(text),public.alter_media_can_delete(text) to authenticated;
create policy alter_profile_insert on storage.objects for insert to authenticated with check(bucket_id='alter-profile' and split_part(name,'/',1)=auth.uid()::text and name ~ '^[0-9a-f-]{36}/[0-9a-f-]{36}\.jpg$');
create policy alter_profile_read on storage.objects for select to authenticated using(bucket_id='alter-profile' and public.alter_media_can_read(name));
create policy alter_profile_delete on storage.objects for delete to authenticated using(bucket_id='alter-profile' and public.alter_media_can_delete(name));
create function public.set_profile_media(slot_input int,expected_revision int,path_input text) returns jsonb language plpgsql security definer set search_path='' as $$
declare u uuid:=auth.uid();m alter_private.profile_media;old_path text;
begin
if not alter_private.eligible(u) or slot_input is null or slot_input not between 0 and 3 or expected_revision is null or expected_revision<0 then raise exception 'Invalid media';end if;
perform pg_advisory_xact_lock(hashtextextended(u::text||':profile-media',0));
if path_input is not null and (split_part(path_input,'/',1)<>u::text or path_input !~ '^[0-9a-f-]{36}/[0-9a-f-]{36}\.jpg$' or not exists(select 1 from storage.objects where bucket_id='alter-profile' and name=path_input)) then raise exception 'Invalid uploaded media';end if;
select * into m from alter_private.profile_media where user_id=u and slot=slot_input;
if coalesce(m.revision,0)<>expected_revision then raise exception 'Photo changed; refresh and retry';end if;
old_path:=m.path;
insert into alter_private.profile_media(user_id,slot,path) values(u,slot_input,path_input) on conflict(user_id,slot) do update set path=excluded.path,revision=alter_private.profile_media.revision+1 returning * into m;
return jsonb_build_object('slot',m.slot,'path',m.path,'revision',m.revision,'previousPath',old_path);end;$$;
revoke all on function public.set_profile_media(int,int,text) from public,anon;
grant execute on function public.set_profile_media(int,int,text) to authenticated;
create or replace function alter_private.profile_json(p alter_private.profiles) returns jsonb language sql stable set search_path='' as $$
select jsonb_build_object('id',p.id,'display_name',p.display_name,'username',p.username,'age',extract(year from age(current_date,p.birth_date))::int,'gender',p.gender,'bio',p.bio,'languages',p.languages,'interests',p.interests,'media',(select coalesce(jsonb_agg(jsonb_build_object('slot',m.slot,'path',m.path,'revision',m.revision) order by m.slot),'[]'::jsonb) from alter_private.profile_media m where m.user_id=p.id));
$$;
commit;
