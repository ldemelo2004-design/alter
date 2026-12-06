begin;
create table alter_private.notifications(id bigint generated always as identity primary key,user_id uuid not null references alter_private.profiles(id) on delete cascade,kind text not null check(kind in ('request','message','contact')),created_at timestamptz not null default now(),read_at timestamptz);
create index on alter_private.notifications(user_id,created_at desc);
alter table alter_private.notifications enable row level security;
revoke all on alter_private.notifications from public,anon,authenticated;
create function alter_private.notice(u uuid,k text) returns void language sql set search_path='' as $$
insert into alter_private.notifications(user_id,kind) values(u,k);
$$;
create function alter_private.notify_message() returns trigger language plpgsql set search_path='' as $$
declare other uuid;
begin
if new.thread_id is null then return new;end if;
select case when a=new.sender then b else a end into other from alter_private.threads where id=new.thread_id;
if other is not null then perform alter_private.notice(other,'message');end if;return new;end;$$;
create trigger notify_message after insert on alter_private.messages for each row execute function alter_private.notify_message();
create function alter_private.notify_contact() returns trigger language plpgsql set search_path='' as $$
begin
if tg_op='INSERT' then perform alter_private.notice(new.recipient,'request');
elsif new.state='accepted' and old.state='pending' then perform alter_private.notice(new.sender,'contact');end if;return new;end;$$;
create trigger notify_contact after insert or update of state on alter_private.contact_requests for each row execute function alter_private.notify_contact();
create function public.list_notifications() returns jsonb language sql stable security definer set search_path='' as $$
select coalesce(jsonb_agg(to_jsonb(n) order by n.created_at desc,n.id desc),'[]'::jsonb) from (select id,kind,created_at,read_at from alter_private.notifications where user_id=auth.uid() order by created_at desc,id desc limit 50)n;$$;
create function public.read_notifications() returns void language sql security definer set search_path='' as $$
update alter_private.notifications set read_at=now() where user_id=auth.uid() and read_at is null;$$;
create or replace function public.save_privacy(visible_input boolean,policy_input text) returns jsonb language plpgsql security definer set search_path='' as $$
begin if not alter_private.eligible(auth.uid()) or visible_input is null or policy_input not in ('request','closed') then raise exception 'Invalid privacy';end if;
perform pg_advisory_xact_lock(8042187);
update alter_private.profiles set discoverable=visible_input,contact_policy=policy_input where id=auth.uid();
if policy_input='closed' then update alter_private.contact_requests set state='declined' where recipient=auth.uid() and state='pending';end if;
return public.my_privacy();end;$$;
create or replace function public.block_person(target uuid) returns void language plpgsql security definer set search_path='' as $$
declare u uuid:=auth.uid();begin
if not alter_private.eligible(u) or target=u then raise exception 'Invalid block';end if;
perform pg_advisory_xact_lock(8042187);insert into alter_private.blocks(blocker,blocked) values(u,target) on conflict do nothing;perform alter_private.cleanup();
update alter_private.contact_requests set state='declined' where state='pending' and ((sender=u and recipient=target) or (sender=target and recipient=u));
perform alter_private.touch_sync(u);perform alter_private.touch_sync(target);end;$$;
create function public.list_blocks() returns jsonb language sql stable security definer set search_path='' as $$
select coalesce(jsonb_agg(jsonb_build_object('id',b.blocked,'name',p.display_name) order by b.created_at desc),'[]'::jsonb) from alter_private.blocks b join alter_private.profiles p on p.id=b.blocked where b.blocker=auth.uid();$$;
create function public.unblock_person(target uuid) returns void language plpgsql security definer set search_path='' as $$
begin if auth.uid() is null then raise exception 'Unauthorized';end if;perform pg_advisory_xact_lock(8042187);delete from alter_private.blocks where blocker=auth.uid() and blocked=target;end;$$;
create or replace function alter_private.profile_json(p alter_private.profiles) returns jsonb language sql stable set search_path='' as $$
select jsonb_build_object('id',p.id,'display_name',p.display_name,'username',p.username,'age',extract(year from age(current_date,p.birth_date))::int,'gender',p.gender,'bio',p.bio,'languages',p.languages,'interests',p.interests,'online',p.discoverable and exists(select 1 from alter_private.presence where user_id=p.id and expires_at>now()),'media',(select coalesce(jsonb_agg(jsonb_build_object('slot',m.slot,'path',m.path,'revision',m.revision) order by m.slot),'[]'::jsonb) from alter_private.profile_media m where m.user_id=p.id));$$;
revoke all on function alter_private.notice(uuid,text),alter_private.notify_message(),alter_private.notify_contact() from public,anon,authenticated;
revoke all on function public.list_notifications(),public.read_notifications(),public.list_blocks(),public.unblock_person(uuid) from public,anon;
grant execute on function public.list_notifications(),public.read_notifications(),public.list_blocks(),public.unblock_person(uuid) to authenticated;
commit;