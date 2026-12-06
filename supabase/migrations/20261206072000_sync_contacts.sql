begin;
-- Invalidation channel only: never publish message contents or peer decisions.
create table public.alter_sync(user_id uuid primary key references auth.users(id) on delete cascade,revision bigint not null default 1,updated_at timestamptz not null default now());
alter table public.alter_sync enable row level security;
revoke all on public.alter_sync from public,anon,authenticated;
grant select on public.alter_sync to authenticated;
create policy own_sync on public.alter_sync for select to authenticated using(user_id=(select auth.uid()));
do $$begin if exists(select 1 from pg_publication where pubname='supabase_realtime') then alter publication supabase_realtime add table public.alter_sync;end if;end$$;
create function alter_private.touch_sync(u uuid) returns void language sql set search_path='' as $$
insert into public.alter_sync(user_id) values(u) on conflict(user_id) do update set revision=public.alter_sync.revision+1,updated_at=now();
$$;
create function alter_private.sync_message() returns trigger language plpgsql set search_path='' as $$
declare x uuid;y uuid;
begin
if new.session_id is not null then select a,b into x,y from alter_private.sessions where id=new.session_id;else select a,b into x,y from alter_private.threads where id=new.thread_id;end if;
if x is not null then perform alter_private.touch_sync(x);perform alter_private.touch_sync(y);end if;return new;end;$$;
create trigger sync_message after insert on alter_private.messages for each row execute function alter_private.sync_message();
create function alter_private.sync_pair() returns trigger language plpgsql set search_path='' as $$
begin
-- Private votes never cause a peer notification. Only public state transitions do.
if tg_op='UPDATE' then if new.state=old.state then return new;end if;end if;
perform alter_private.touch_sync(new.a);perform alter_private.touch_sync(new.b);return new;end;$$;
create trigger sync_session after insert or update of state on alter_private.sessions for each row execute function alter_private.sync_pair();
alter table alter_private.profiles add column contact_policy text not null default 'request' check(contact_policy in ('request','closed'));
create table alter_private.contact_requests(id uuid primary key default gen_random_uuid(),sender uuid not null references alter_private.profiles(id) on delete cascade,recipient uuid not null references alter_private.profiles(id) on delete cascade,state text not null default 'pending' check(state in ('pending','accepted','declined')),created_at timestamptz not null default now(),unique(sender,recipient),check(sender<>recipient));
create table alter_private.thread_settings(user_id uuid not null references alter_private.profiles(id) on delete cascade,thread_id uuid not null references alter_private.threads(id) on delete cascade,archived boolean not null default false,read_at timestamptz not null default '-infinity',primary key(user_id,thread_id));
alter table alter_private.contact_requests enable row level security;
alter table alter_private.thread_settings enable row level security;
revoke all on alter_private.contact_requests,alter_private.thread_settings from public,anon,authenticated;
create function public.my_privacy() returns jsonb language sql stable security definer set search_path='' as $$select jsonb_build_object('discoverable',discoverable,'contact_policy',contact_policy) from alter_private.profiles where id=auth.uid()$$;
create function public.save_privacy(visible_input boolean,policy_input text) returns jsonb language plpgsql security definer set search_path='' as $$
begin if not alter_private.eligible(auth.uid()) or visible_input is null or policy_input not in ('request','closed') then raise exception 'Invalid privacy';end if;
update alter_private.profiles set discoverable=visible_input,contact_policy=policy_input where id=auth.uid();
if policy_input='closed' then update alter_private.contact_requests set state='declined' where recipient=auth.uid() and state='pending';end if;
return public.my_privacy();end;$$;
create function public.request_contact(target uuid) returns jsonb language plpgsql security definer set search_path='' as $$
declare u uuid:=auth.uid();r alter_private.contact_requests;t uuid;
begin perform pg_advisory_xact_lock(8042187);
if not alter_private.allowed_pair(u,target) then raise exception 'Contact unavailable';end if;
select id into t from alter_private.threads where a=least(u,target) and b=greatest(u,target);
if t is not null then return jsonb_build_object('state','accepted','threadId',t);end if;
if not exists(select 1 from alter_private.profiles where id=target and discoverable and contact_policy='request') then raise exception 'Contact unavailable';end if;
if (select count(*) from alter_private.contact_requests where sender=u and created_at>now()-interval '1 hour')>=10 then raise exception 'Rate limit';end if;
insert into alter_private.contact_requests(sender,recipient) values(u,target) on conflict(sender,recipient) do nothing returning * into r;
if r.id is null then select * into r from alter_private.contact_requests where sender=u and recipient=target;else perform alter_private.touch_sync(target);end if;
return jsonb_build_object('state',r.state);end;$$;
create function public.list_contact_requests() returns jsonb language sql stable security definer set search_path='' as $$
select coalesce(jsonb_agg(jsonb_build_object('id',r.id,'peer',r.sender,'name',p.display_name,'created_at',r.created_at) order by r.created_at desc),'[]'::jsonb) from alter_private.contact_requests r join alter_private.profiles p on p.id=r.sender where r.recipient=auth.uid() and r.state='pending' and alter_private.allowed_pair(r.sender,r.recipient) limit 100;$$;
create function public.decide_contact(request_input uuid,accept_input boolean) returns jsonb language plpgsql security definer set search_path='' as $$
declare r alter_private.contact_requests;tid uuid;u uuid:=auth.uid();
begin perform pg_advisory_xact_lock(8042187);
select * into r from alter_private.contact_requests where id=request_input and recipient=u for update;
if r.id is null or r.state<>'pending' or accept_input is null or not alter_private.allowed_pair(r.sender,u) then raise exception 'Request unavailable';end if;
if accept_input and not exists(select 1 from alter_private.profiles where id=u and contact_policy='request') then raise exception 'Contact closed';end if;
update alter_private.contact_requests set state=case when accept_input then 'accepted' else 'declined' end where id=r.id;
if accept_input then insert into alter_private.threads(a,b) values(least(u,r.sender),greatest(u,r.sender)) on conflict(a,b) do update set a=excluded.a returning id into tid;end if;
perform alter_private.touch_sync(r.sender);perform alter_private.touch_sync(u);return jsonb_build_object('threadId',tid);end;$$;
create function public.set_thread_state(id_input uuid,archive_input boolean,mark_read boolean) returns void language plpgsql security definer set search_path='' as $$
declare u uuid:=auth.uid();begin
if not alter_private.can_chat(u,'thread',id_input) then raise exception 'Unauthorized conversation';end if;
insert into alter_private.thread_settings(user_id,thread_id,archived,read_at) values(u,id_input,coalesce(archive_input,false),case when mark_read then now() else '-infinity'::timestamptz end)
on conflict(user_id,thread_id) do update set archived=coalesce(archive_input,alter_private.thread_settings.archived),read_at=case when mark_read then now() else alter_private.thread_settings.read_at end;
end;$$;
create or replace function public.list_threads() returns jsonb language sql stable security definer set search_path='' as $$
select coalesce(jsonb_agg(jsonb_build_object('id',t.id,'name',p.display_name,'peer',p.id,'archived',coalesce(s.archived,false),'unread',(select count(*) from alter_private.messages m where m.thread_id=t.id and m.sender<>auth.uid() and m.created_at>coalesce(s.read_at,'-infinity'::timestamptz)),'preview',(select body from alter_private.messages m where m.thread_id=t.id order by m.created_at desc,m.id desc limit 1)) order by t.created_at desc),'[]'::jsonb) from alter_private.threads t join alter_private.profiles p on p.id=case when t.a=auth.uid() then t.b else t.a end left join alter_private.thread_settings s on s.user_id=auth.uid() and s.thread_id=t.id where (t.a=auth.uid() or t.b=auth.uid()) and alter_private.allowed_pair(t.a,t.b);$$;
revoke all on function alter_private.touch_sync(uuid),alter_private.sync_message(),alter_private.sync_pair() from public,anon,authenticated;
revoke all on function public.my_privacy(),public.save_privacy(boolean,text),public.request_contact(uuid),public.list_contact_requests(),public.decide_contact(uuid,boolean),public.set_thread_state(uuid,boolean,boolean) from public,anon;
grant execute on function public.my_privacy(),public.save_privacy(boolean,text),public.request_contact(uuid),public.list_contact_requests(),public.decide_contact(uuid,boolean),public.set_thread_state(uuid,boolean,boolean) to authenticated;
commit;