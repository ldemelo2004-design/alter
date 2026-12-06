-- Dedicated ALTER database only. Validate in disposable database before deployment.
begin;
create schema if not exists alter_private;
revoke all on schema alter_private from public,anon,authenticated;
create table alter_private.profiles(
 id uuid primary key references auth.users(id) on delete cascade,
 display_name text not null check(length(trim(display_name)) between 1 and 60),
 username text not null unique check(username ~ '^[a-z0-9_]{3,24}$'),
 birth_date date not null,gender text not null default '' check(gender in ('','woman','man','other')),
 bio text not null default '' check(length(bio)<=300),languages text[] not null default '{}' check(cardinality(languages)<=12),
 interests text[] not null default '{}' check(cardinality(interests)<=30),discoverable boolean not null default true,
 suspended_until timestamptz,created_at timestamptz not null default now()
);
create table alter_private.preferences(user_id uuid references alter_private.profiles(id) on delete cascade,scope text check(scope in ('live','discover')),revision integer not null default 1 check(revision>0),filters jsonb not null,primary key(user_id,scope));
create table alter_private.blocks(blocker uuid references alter_private.profiles(id) on delete cascade,blocked uuid references alter_private.profiles(id) on delete cascade,created_at timestamptz not null default now(),primary key(blocker,blocked),check(blocker<>blocked));
create table alter_private.presence(user_id uuid primary key references alter_private.profiles(id) on delete cascade,expires_at timestamptz not null);
create table alter_private.queue(user_id uuid primary key references alter_private.profiles(id) on delete cascade,mode text not null check(mode='text'),filters jsonb not null,joined_at timestamptz not null default now(),expires_at timestamptz not null);
create table alter_private.sessions(id uuid primary key default gen_random_uuid(),a uuid not null references alter_private.profiles(id) on delete cascade,b uuid not null references alter_private.profiles(id) on delete cascade,mode text not null check(mode='text'),created_at timestamptz not null default now(),ends_at timestamptz not null default now()+interval '5 minutes',decision_until timestamptz not null default now()+interval '5 minutes 30 seconds',state text not null default 'active' check(state in ('active','decision','continued','ended')),a_yes boolean not null default false,b_yes boolean not null default false,check(a<b));
-- Unique membership enforces one open session per participant across both columns.
create table alter_private.members(user_id uuid primary key references alter_private.profiles(id) on delete cascade,session_id uuid not null references alter_private.sessions(id) on delete cascade);
create table alter_private.threads(id uuid primary key default gen_random_uuid(),a uuid not null references alter_private.profiles(id) on delete cascade,b uuid not null references alter_private.profiles(id) on delete cascade,created_at timestamptz not null default now(),unique(a,b),check(a<b));
create table alter_private.messages(id uuid primary key default gen_random_uuid(),sender uuid not null references alter_private.profiles(id) on delete cascade,session_id uuid references alter_private.sessions(id) on delete cascade,thread_id uuid references alter_private.threads(id) on delete cascade,client_id uuid not null,body text not null check(length(trim(body)) between 1 and 4000),created_at timestamptz not null default clock_timestamp(),unique(sender,client_id),check((session_id is null)<>(thread_id is null)));
create table alter_private.reports(id uuid primary key default gen_random_uuid(),reporter uuid not null references alter_private.profiles(id) on delete cascade,target uuid not null references alter_private.profiles(id) on delete cascade,reason text not null check(reason in ('harassment','sexual','spam','other')),created_at timestamptz not null default now(),status text not null default 'pending' check(status in ('pending','reviewed')),check(reporter<>target));
create index on alter_private.queue(expires_at,joined_at);
create index on alter_private.sessions(a,b,created_at);
create index on alter_private.threads(b);
create index on alter_private.messages(session_id,created_at,id);
create index on alter_private.messages(thread_id,created_at,id);
create index on alter_private.messages(sender,created_at);
do $$declare r record;begin for r in select tablename from pg_tables where schemaname='alter_private' loop execute format('alter table alter_private.%I enable row level security',r.tablename);end loop;end$$;
revoke all on all tables in schema alter_private from public,anon,authenticated;
create function alter_private.eligible(u uuid) returns boolean language sql stable set search_path='' as $$
select exists(select 1 from alter_private.profiles p where p.id=u and extract(year from age(current_date,p.birth_date)) between 18 and 90 and (p.suspended_until is null or p.suspended_until<=now()));
$$;
create function alter_private.allowed_pair(x uuid,y uuid) returns boolean language sql stable set search_path='' as $$
select x<>y and alter_private.eligible(x) and alter_private.eligible(y) and not exists(select 1 from alter_private.blocks where (blocker=x and blocked=y) or (blocker=y and blocked=x));
$$;
create function alter_private.profile_json(p alter_private.profiles) returns jsonb language sql stable set search_path='' as $$
select jsonb_build_object('id',p.id,'display_name',p.display_name,'username',p.username,'age',extract(year from age(current_date,p.birth_date))::int,'gender',p.gender,'bio',p.bio,'languages',p.languages,'interests',p.interests);
$$;
create function alter_private.valid_filters(f jsonb) returns boolean language plpgsql immutable set search_path='' as $$
begin
if jsonb_typeof(f) is distinct from 'object' or jsonb_typeof(f->'minAge') is distinct from 'number' or jsonb_typeof(f->'maxAge') is distinct from 'number' or jsonb_typeof(f->'gender') is distinct from 'string' or jsonb_typeof(f->'language') is distinct from 'string' then return false;end if;
return (f->>'minAge') ~ '^[0-9]+$' and (f->>'maxAge') ~ '^[0-9]+$' and (f->>'minAge')::numeric between 18 and 90 and (f->>'maxAge')::numeric between 18 and 90 and (f->>'minAge')::numeric <=(f->>'maxAge')::numeric and f->>'gender' in ('','woman','man','other') and length(f->>'language')<=40;
exception when others then return false;end;$$;
create function alter_private.matches(f jsonb,p alter_private.profiles) returns boolean language sql stable set search_path='' as $$
select extract(year from age(current_date,p.birth_date)) between (f->>'minAge')::int and (f->>'maxAge')::int and (f->>'gender'='' or p.gender=f->>'gender') and (f->>'language'='' or exists(select 1 from unnest(p.languages) l where lower(l)=lower(f->>'language')));
$$;
create function public.my_profile() returns jsonb language sql stable security definer set search_path='' as $$
select alter_private.profile_json(p) from alter_private.profiles p where p.id=auth.uid();$$;
create function public.save_profile(name_input text,username_input text,birth_input date,gender_input text,bio_input text,languages_input text[],interests_input text[]) returns jsonb language plpgsql security definer set search_path='' as $$
declare u uuid:=auth.uid(); p alter_private.profiles; d date;
begin
if u is null then raise exception 'Unauthorized';end if;
select birth_date into d from alter_private.profiles where id=u;d:=coalesce(d,birth_input);
if d is null or extract(year from age(current_date,d)) not between 18 and 90 then raise exception 'Age not allowed';end if;
if exists(select 1 from unnest(languages_input||interests_input) x where length(x)>60) then raise exception 'Invalid profile tags';end if;
insert into alter_private.profiles(id,display_name,username,birth_date,gender,bio,languages,interests) values(u,trim(name_input),lower(trim(username_input)),d,gender_input,bio_input,languages_input,interests_input)
on conflict(id) do update set display_name=excluded.display_name,username=excluded.username,gender=excluded.gender,bio=excluded.bio,languages=excluded.languages,interests=excluded.interests returning * into p;
return alter_private.profile_json(p);end;$$;
create function public.my_preferences() returns jsonb language sql stable security definer set search_path='' as $$
select coalesce(jsonb_object_agg(scope,jsonb_build_object('revision',revision,'filters',filters)),'{}'::jsonb) from alter_private.preferences where user_id=auth.uid();$$;
create function public.save_preferences(scope_input text,expected_revision int,criteria jsonb) returns jsonb language plpgsql security definer set search_path='' as $$
declare u uuid:=auth.uid(); p alter_private.preferences;
begin
if not alter_private.eligible(u) or scope_input not in ('live','discover') or not alter_private.valid_filters(criteria) then raise exception 'Invalid preferences';end if;
if expected_revision=0 then insert into alter_private.preferences(user_id,scope,filters) values(u,scope_input,criteria) on conflict do nothing returning * into p;
else update alter_private.preferences set filters=criteria,revision=revision+1 where user_id=u and scope=scope_input and revision=expected_revision returning * into p;end if;
if p.user_id is null then raise exception 'Preferences changed; reload and retry';end if;
return jsonb_build_object('revision',p.revision,'filters',p.filters);end;$$;
create function public.discover_people(criteria jsonb) returns jsonb language plpgsql stable security definer set search_path='' as $$
begin
if not alter_private.eligible(auth.uid()) or not alter_private.valid_filters(criteria) then raise exception 'Invalid discovery';end if;
return (select coalesce(jsonb_agg(alter_private.profile_json(p)),'[]'::jsonb) from (select x.* from alter_private.profiles x where x.discoverable and alter_private.allowed_pair(auth.uid(),x.id) and alter_private.matches(criteria,x) order by x.username limit 50)p);
end;$$;
create function public.heartbeat() returns void language plpgsql security definer set search_path='' as $$
begin if not alter_private.eligible(auth.uid()) then raise exception 'Unauthorized';end if;
insert into alter_private.presence values(auth.uid(),now()+interval '55 seconds') on conflict(user_id) do update set expires_at=excluded.expires_at;
end;$$;
-- Initial transaction coordinator; single global lock is a documented scaling constraint.
create function alter_private.cleanup() returns void language plpgsql set search_path='' as $$
begin
update alter_private.sessions set state='decision' where state='active' and ends_at<=now();
update alter_private.sessions set state='ended' where state in ('active','decision') and (decision_until<=now() or not alter_private.allowed_pair(a,b));
delete from alter_private.members m using alter_private.sessions s where m.session_id=s.id and s.state in ('ended','continued');
delete from alter_private.queue where expires_at<=now();
end;$$;
create function alter_private.snapshot(u uuid) returns jsonb language plpgsql set search_path='' as $$
declare s alter_private.sessions;peer uuid;nm text;tid uuid;
begin
select x.* into s from alter_private.sessions x join alter_private.members m on m.session_id=x.id where m.user_id=u;
if s.id is not null then
peer:=case when s.a=u then s.b else s.a end;select display_name into nm from alter_private.profiles where id=peer;
return jsonb_build_object('state',s.state,'id',s.id,'peer',peer,'name',nm,'endsAt',s.ends_at,'serverAt',now(),'accepted',case when s.a=u then s.a_yes else s.b_yes end);
end if;
if exists(select 1 from alter_private.queue where user_id=u) then return jsonb_build_object('state','queued','serverAt',now());end if;
select * into s from alter_private.sessions where (a=u or b=u) and state='continued' and decision_until>now()-interval '15 seconds' order by created_at desc limit 1;
if s.id is not null and alter_private.allowed_pair(s.a,s.b) then select id into tid from alter_private.threads where a=s.a and b=s.b;select display_name into nm from alter_private.profiles where id=case when s.a=u then s.b else s.a end;return jsonb_build_object('state','continued','conversationId',tid,'name',nm,'serverAt',now());end if;
return jsonb_build_object('state','idle','serverAt',now());end;$$;
create function public.live_status() returns jsonb language plpgsql security definer set search_path='' as $$
declare u uuid:=auth.uid();begin
if not alter_private.eligible(u) then raise exception 'Unauthorized';end if;
perform pg_advisory_xact_lock(8042187);perform alter_private.cleanup();
update alter_private.queue set expires_at=now()+interval '20 seconds' where user_id=u;
return alter_private.snapshot(u);end;$$;
create function public.join_live(mode_input text) returns jsonb language plpgsql security definer set search_path='' as $$
declare u uuid:=auth.uid();v uuid;f jsonb;p alter_private.profiles;s alter_private.sessions;
begin
if not alter_private.eligible(u) or mode_input is distinct from 'text' then raise exception 'Mode unavailable';end if;
perform pg_advisory_xact_lock(8042187);perform alter_private.cleanup();
if exists(select 1 from alter_private.members where user_id=u) then return alter_private.snapshot(u);end if;
select * into p from alter_private.profiles where id=u;select filters into f from alter_private.preferences where user_id=u and scope='live';
f:=coalesce(f,'{"minAge":18,"maxAge":90,"gender":"","language":""}'::jsonb);
insert into alter_private.queue(user_id,mode,filters,expires_at) values(u,mode_input,f,now()+interval '20 seconds') on conflict(user_id) do update set filters=excluded.filters,expires_at=excluded.expires_at;
select q.user_id into v from alter_private.queue q join alter_private.profiles x on x.id=q.user_id
where q.user_id<>u and q.mode=mode_input and q.expires_at>now() and alter_private.allowed_pair(u,q.user_id) and alter_private.matches(f,x) and alter_private.matches(q.filters,p)
and not exists(select 1 from alter_private.members where user_id=q.user_id)
and not exists(select 1 from alter_private.threads where a=least(u,q.user_id) and b=greatest(u,q.user_id))
and not exists(select 1 from alter_private.sessions where a=least(u,q.user_id) and b=greatest(u,q.user_id) and created_at>now()-interval '10 minutes')
order by q.joined_at,q.user_id limit 1;
if v is null then return alter_private.snapshot(u);end if;
insert into alter_private.sessions(a,b,mode) values(least(u,v),greatest(u,v),mode_input) returning * into s;
insert into alter_private.members values(u,s.id),(v,s.id);
delete from alter_private.queue where user_id in(u,v);
return alter_private.snapshot(u);end;$$;
create function public.live_action(session_input uuid,action_input text) returns jsonb language plpgsql security definer set search_path='' as $$
declare u uuid:=auth.uid();s alter_private.sessions;tid uuid;
begin
if not alter_private.eligible(u) then raise exception 'Unauthorized';end if;
perform pg_advisory_xact_lock(8042187);perform alter_private.cleanup();
if action_input='cancel' and session_input is null then delete from alter_private.queue where user_id=u;
-- If cancellation raced with a match, close the just-created session.
select x.* into s from alter_private.sessions x join alter_private.members m on m.session_id=x.id where m.user_id=u;
if s.id is not null then update alter_private.sessions set state='ended' where id=s.id;delete from alter_private.members where session_id=s.id;end if;
return jsonb_build_object('state','idle','serverAt',now());end if;
select * into s from alter_private.sessions where id=session_input and (a=u or b=u) for update;
if s.id is null then raise exception 'Unauthorized session';end if;
if action_input in ('end','next') then update alter_private.sessions set state='ended' where id=s.id and state in ('active','decision');delete from alter_private.members where session_id=s.id;return jsonb_build_object('state','idle','serverAt',now());end if;
if action_input<>'continue' or s.state not in ('active','decision') or s.decision_until<=now() or not alter_private.allowed_pair(s.a,s.b) then raise exception 'Session unavailable';end if;
update alter_private.sessions set a_yes=a_yes or a=u,b_yes=b_yes or b=u where id=s.id returning * into s;
if s.a_yes and s.b_yes then insert into alter_private.threads(a,b) values(s.a,s.b) on conflict(a,b) do update set a=excluded.a returning id into tid;update alter_private.sessions set state='continued' where id=s.id;delete from alter_private.members where session_id=s.id;end if;
return alter_private.snapshot(u);end;$$;
create function alter_private.can_chat(u uuid,scope_input text,id_input uuid) returns boolean language sql stable set search_path='' as $$
select case when scope_input='live' then exists(select 1 from alter_private.sessions s where s.id=id_input and (s.a=u or s.b=u) and s.state='active' and s.ends_at>now() and alter_private.allowed_pair(s.a,s.b)) when scope_input='thread' then exists(select 1 from alter_private.threads t where t.id=id_input and (t.a=u or t.b=u) and alter_private.allowed_pair(t.a,t.b)) else false end;$$;
create function public.list_threads() returns jsonb language sql stable security definer set search_path='' as $$
select coalesce(jsonb_agg(jsonb_build_object('id',t.id,'name',p.display_name) order by t.created_at desc),'[]'::jsonb) from alter_private.threads t join alter_private.profiles p on p.id=case when t.a=auth.uid() then t.b else t.a end where (t.a=auth.uid() or t.b=auth.uid()) and alter_private.allowed_pair(t.a,t.b);$$;
create function public.read_messages(scope_input text,id_input uuid) returns jsonb language plpgsql stable security definer set search_path='' as $$
begin if not alter_private.can_chat(auth.uid(),scope_input,id_input) then raise exception 'Unauthorized conversation';end if;
return (select coalesce(jsonb_agg(to_jsonb(m) order by m.created_at,m.id),'[]'::jsonb) from (select id,sender,body,created_at from alter_private.messages where (scope_input='live' and session_id=id_input) or (scope_input='thread' and thread_id=id_input) order by created_at desc,id desc limit 100)m);end;$$;
create function public.send_message(scope_input text,id_input uuid,body_input text,client_input uuid) returns uuid language plpgsql security definer set search_path='' as $$
declare u uuid:=auth.uid();mid uuid;
begin
perform pg_advisory_xact_lock(8042187);
if not alter_private.can_chat(u,scope_input,id_input) then raise exception 'Unauthorized conversation';end if;
if body_input is null or length(trim(body_input)) not between 1 and 4000 or client_input is null then raise exception 'Invalid message';end if;
select id into mid from alter_private.messages where sender=u and client_id=client_input and ((scope_input='live' and session_id=id_input) or (scope_input='thread' and thread_id=id_input));if mid is not null then return mid;end if;
if (select count(*) from alter_private.messages where sender=u and created_at>now()-interval '10 seconds')>=15 then raise exception 'Rate limit';end if;
insert into alter_private.messages(sender,session_id,thread_id,client_id,body) values(u,case when scope_input='live' then id_input end,case when scope_input='thread' then id_input end,client_input,trim(body_input)) returning id into mid;return mid;end;$$;
create function public.block_person(target uuid) returns void language plpgsql security definer set search_path='' as $$
declare u uuid:=auth.uid();begin
if not alter_private.eligible(u) or target=u then raise exception 'Invalid block';end if;
perform pg_advisory_xact_lock(8042187);insert into alter_private.blocks(blocker,blocked) values(u,target) on conflict do nothing;perform alter_private.cleanup();end;$$;
create function public.report_person(target uuid,reason_input text) returns uuid language plpgsql security definer set search_path='' as $$
declare u uuid:=auth.uid();r uuid;begin
if not alter_private.eligible(u) or target=u then raise exception 'Invalid report';end if;
if (select count(*) from alter_private.reports where reporter=u and created_at>now()-interval '1 hour')>=10 then raise exception 'Rate limit';end if;
insert into alter_private.reports(reporter,target,reason) values(u,target,reason_input) returning id into r;return r;end;$$;
revoke all on all functions in schema alter_private from public,anon,authenticated;
revoke all on function public.my_profile(),public.save_profile(text,text,date,text,text,text[],text[]),public.my_preferences(),public.save_preferences(text,int,jsonb),public.discover_people(jsonb),public.heartbeat(),public.live_status(),public.join_live(text),public.live_action(uuid,text),public.list_threads(),public.read_messages(text,uuid),public.send_message(text,uuid,text,uuid),public.block_person(uuid),public.report_person(uuid,text) from public,anon;
grant execute on function public.my_profile(),public.save_profile(text,text,date,text,text,text[],text[]),public.my_preferences(),public.save_preferences(text,int,jsonb),public.discover_people(jsonb),public.heartbeat(),public.live_status(),public.join_live(text),public.live_action(uuid,text),public.list_threads(),public.read_messages(text,uuid),public.send_message(text,uuid,text,uuid),public.block_person(uuid),public.report_person(uuid,text) to authenticated;
commit;
