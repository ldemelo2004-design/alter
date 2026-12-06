\set ON_ERROR_STOP on
begin;
insert into auth.users values ('00000000-0000-0000-0000-000000000011'),('00000000-0000-0000-0000-000000000012');
set local role authenticated;
select set_config('request.jwt.claim.sub','00000000-0000-0000-0000-000000000011',true);
select public.save_profile('Photo owner','photoowner','2000-01-01','man','',array['pt'],array['music']);
insert into storage.objects(bucket_id,name) values('alter-profile','00000000-0000-0000-0000-000000000011/00000000-0000-0000-0000-000000000021.jpg');
select public.set_profile_media(0,0,'00000000-0000-0000-0000-000000000011/00000000-0000-0000-0000-000000000021.jpg');
do $$begin if public.alter_media_can_delete('00000000-0000-0000-0000-000000000011/00000000-0000-0000-0000-000000000021.jpg') then raise exception 'Referenced image deletable';end if;end$$;
select set_config('request.jwt.claim.sub','00000000-0000-0000-0000-000000000012',true);
select public.save_profile('Viewer','viewer','2000-01-01','woman','',array['pt'],array['music']);
do $$begin if not public.alter_media_can_read('00000000-0000-0000-0000-000000000011/00000000-0000-0000-0000-000000000021.jpg') then raise exception 'Eligible viewer denied';end if;end$$;
select public.block_person('00000000-0000-0000-0000-000000000011');
do $$begin if public.alter_media_can_read('00000000-0000-0000-0000-000000000011/00000000-0000-0000-0000-000000000021.jpg') then raise exception 'Blocked viewer allowed';end if;end$$;
select set_config('request.jwt.claim.sub','00000000-0000-0000-0000-000000000011',true);
select public.set_profile_media(0,1,null);
do $$begin if not public.alter_media_can_delete('00000000-0000-0000-0000-000000000011/00000000-0000-0000-0000-000000000021.jpg') then raise exception 'Removed image still referenced';end if;end$$;
rollback;
