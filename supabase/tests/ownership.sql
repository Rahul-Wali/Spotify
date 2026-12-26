-- Run only in a disposable test project after the migration and seed.
begin;
insert into auth.users(id,email) values
('30000000-0000-4000-8000-000000000001','a@example.invalid'),('30000000-0000-4000-8000-000000000002','b@example.invalid');
insert into public.songs(id,title,artist_id,album_id,duration,audio_url,is_active)
values ('40000000-0000-4000-8000-000000000001','Test','10000000-0000-4000-8000-000000000001','20000000-0000-4000-8000-000000000001',20,'https://example.invalid/test.mp3',true);
set local role authenticated;
set local request.jwt.claim.sub='30000000-0000-4000-8000-000000000001';
select public.save_mix('50000000-0000-4000-8000-000000000001','First','','','{40000000-0000-4000-8000-000000000001}');
select public.save_mix('50000000-0000-4000-8000-000000000001','Renamed','','','{40000000-0000-4000-8000-000000000001}');
insert into public.liked_songs(user_id,song_id) select auth.uid(),id from public.songs;
set local request.jwt.claim.sub='30000000-0000-4000-8000-000000000002';
do $$
begin
 if exists(select from public.playlists where title='Renamed') or exists(select from public.liked_songs)
 or exists(select from public.playlist_songs where playlist_id='50000000-0000-4000-8000-000000000001')
 or exists(select from public.profiles where id<>auth.uid()) then raise exception 'privacy failure';end if;
 begin
 perform public.save_mix('50000000-0000-4000-8000-000000000001','Stolen','','','{}');
 raise exception 'cross-user update allowed';
 exception when insufficient_privilege then null;end;
 begin
 update public.songs set is_active=false;
 raise exception 'catalog update allowed';
 exception when insufficient_privilege then null;end;
end $$;
rollback;
