\set ON_ERROR_STOP on
begin;
insert into auth.users(id) values ('00000000-0000-0000-0000-000000000001'),('00000000-0000-0000-0000-000000000002'),('00000000-0000-0000-0000-000000000003');
set local role authenticated;
select set_config('request.jwt.claim.sub','00000000-0000-0000-0000-000000000001',true);
select public.save_profile('Alpha','alpha','2000-01-01','man','',array['pt'],array['music']);
select public.save_preferences('live',0,'{"minAge":18,"maxAge":90,"gender":"","language":"pt"}');
do $$begin if (public.join_live('text')->>'state')<>'queued' then raise exception 'Expected queue';end if;end$$;
select set_config('request.jwt.claim.sub','00000000-0000-0000-0000-000000000002',true);
select public.save_profile('Beta','beta','2000-01-01','woman','',array['pt'],array['music']);
select public.join_live('text');
do $$declare s jsonb;id uuid;begin s:=public.live_status();if s->>'state'<>'active' then raise exception 'Expected match';end if;id:=(s->>'id')::uuid;perform public.send_message('live',id,'hello','10000000-0000-0000-0000-000000000001');perform public.send_message('live',id,'hello','10000000-0000-0000-0000-000000000001');if jsonb_array_length(public.read_messages('live',id))<>1 then raise exception 'Idempotence failed';end if; if public.live_action(id,'continue')->>'state'<>'active' then raise exception 'One-sided acceptance created thread';end if;end$$;
select set_config('request.jwt.claim.sub','00000000-0000-0000-0000-000000000001',true);
do $$declare s jsonb;begin s:=public.live_status();if (s->>'accepted')::boolean then raise exception 'Peer consent leaked';end if;s:=public.live_action((s->>'id')::uuid,'continue');if s->>'state'<>'continued' then raise exception 'Mutual consent failed';end if;if jsonb_array_length(public.list_threads())<>1 then raise exception 'Expected single thread';end if;end$$;
reset role;
do $$begin if has_schema_privilege('authenticated','alter_private','usage') or has_function_privilege('anon','public.join_live(text)','execute') then raise exception 'Privilege leak';end if;end$$;
rollback;
