begin;
create extension if not exists pg_trgm with schema extensions;
create table public.profiles(
 id uuid primary key references auth.users on delete cascade,
 username text not null check(length(trim(username)) between 1 and 80),
 email text, avatar_url text, created_at timestamptz not null default now());
create function public.profile_created() returns trigger language plpgsql security definer set search_path='' as $$
begin
 insert into public.profiles(id,username,email) values(new.id,coalesce(nullif(left(trim(new.raw_user_meta_data->>'username'),80),''),'Listener'),new.email)
 on conflict(id) do update set email=excluded.email;
 return new;
end $$;
revoke execute on function public.profile_created() from public,anon,authenticated;
create trigger pulse_profile after insert or update of email on auth.users for each row execute function public.profile_created();
insert into public.profiles(id,username,email) select id,'Listener',email from auth.users on conflict do nothing;
create table public.artists(
 id uuid primary key default gen_random_uuid(), name text not null, image_url text,
 biography text, created_at timestamptz not null default now());
create table public.albums(
 id uuid primary key default gen_random_uuid(), title text not null,artist_id uuid not null references public.artists,
 artwork_url text,release_date date, description text, unique(id,artist_id));
create table public.songs(
 id uuid primary key default gen_random_uuid(),title text not null,artist_id uuid not null references public.artists,
 album_id uuid not null,artwork_url text,duration integer not null check(duration>0),
 audio_url text not null check(audio_url like 'https://%'),low_url text check(low_url like 'https://%'),
 genre text,release_date date,is_active boolean not null default false,
 downloadable boolean not null default false, lyrics jsonb not null default '{}' check(jsonb_typeof(lyrics)='object'),
 track_number integer not null default 1 check(track_number>0), popularity bigint not null default 0,
 foreign key(album_id,artist_id) references public.albums(id,artist_id));
create table public.playlists(
 id uuid primary key default gen_random_uuid(),user_id uuid references auth.users on delete cascade,
 title text not null check(length(trim(title)) between 1 and 120),description text,artwork_url text,
 is_public boolean not null default false,created_at timestamptz not null default now(),
 check(user_id is not null or is_public));
create table public.playlist_songs(
 id uuid primary key default gen_random_uuid(), playlist_id uuid not null references public.playlists on delete cascade,
 song_id uuid not null references public.songs on delete cascade,position integer not null check(position>=0),
 added_at timestamptz not null default now(),unique(playlist_id,position) deferrable initially deferred,unique(playlist_id,song_id));
create table public.liked_songs(id uuid primary key default gen_random_uuid(),user_id uuid not null references auth.users on delete cascade,song_id uuid not null references public.songs on delete cascade,created_at timestamptz not null default now(),unique(user_id,song_id));
create table public.followed_artists(id uuid primary key default gen_random_uuid(),user_id uuid not null references auth.users on delete cascade,artist_id uuid not null references public.artists on delete cascade,created_at timestamptz not null default now(),unique(user_id,artist_id));
create table public.saved_albums(id uuid primary key default gen_random_uuid(),user_id uuid not null references auth.users on delete cascade,album_id uuid not null references public.albums on delete cascade,created_at timestamptz not null default now(),unique(user_id,album_id));
create table public.listening_history(id uuid primary key default gen_random_uuid(),user_id uuid not null references auth.users on delete cascade,song_id uuid not null references public.songs on delete cascade,played_at timestamptz not null default now());
create table public.user_settings(id uuid primary key default gen_random_uuid(),user_id uuid not null unique references auth.users on delete cascade,settings_json jsonb not null default '{}' check(jsonb_typeof(settings_json)='object'),updated_at timestamptz not null default now());
create index album_artist on public.albums(artist_id,release_date desc);
create index song_album on public.songs(album_id,track_number);
create index song_artist on public.songs(artist_id,popularity desc) where is_active;
create index song_top on public.songs(popularity desc,id) where is_active;
create index song_genre on public.songs(genre) where is_active;
create index by_owner on public.playlists(user_id,created_at desc);
create index playlist_track on public.playlist_songs(song_id);
create index recent_history on public.listening_history(user_id,played_at desc);
create index history_song on public.listening_history(song_id);
create index songs_search on public.songs using gin(title extensions.gin_trgm_ops);
create index albums_search on public.albums using gin(title extensions.gin_trgm_ops);
create index artists_search on public.artists using gin(name extensions.gin_trgm_ops);
create index playlists_search on public.playlists using gin(title extensions.gin_trgm_ops);

do $$
declare t text;
begin
 foreach t in array array['profiles','artists','albums','songs','playlists','playlist_songs','liked_songs','followed_artists','saved_albums','listening_history','user_settings'] loop
 execute format('alter table public.%I enable row level security',t);
 execute format('revoke all on public.%I from public,anon,authenticated',t);
 execute format('grant all on public.%I to service_role',t);
 end loop;
 foreach t in array array['liked_songs','followed_artists','saved_albums','listening_history','user_settings','playlists'] loop
 execute format('create policy owner on public.%I for all to authenticated using(user_id=(select auth.uid())) with check(user_id=(select auth.uid()))',t);
 execute format('grant select,insert,update,delete on public.%I to authenticated',t);
 end loop;
end $$;
grant select on public.profiles to authenticated;
grant update(username,avatar_url) on public.profiles to authenticated;
create policy self on public.profiles for all to authenticated using(id=(select auth.uid())) with check(id=(select auth.uid()));
grant select on public.artists,public.songs,public.albums,public.playlists,public.playlist_songs to anon,authenticated;
create policy readable on public.artists for select using(true);
create policy readable on public.albums for select using(true);
create policy active on public.songs for select using(is_active);
create policy published on public.playlists for select using(is_public);
grant insert,update,delete on public.playlist_songs to authenticated;
create policy visible on public.playlist_songs for select using(exists(select 1 from public.playlists p where p.id=playlist_id));
create policy edit on public.playlist_songs for all to authenticated
 using(exists(select 1 from public.playlists p where p.id=playlist_id and p.user_id=(select auth.uid())))
 with check(exists(select 1 from public.playlists p where p.id=playlist_id and p.user_id=(select auth.uid())) and exists(select 1 from public.songs s where s.id=song_id));

-- Atomic edits keep positions consistent if a track is rejected.
create function public.save_mix(mix uuid, name text, about text, cover text, tracks uuid[]) returns void
language plpgsql security invoker set search_path='' as $$
begin
 insert into public.playlists(id,user_id,title,description,artwork_url) values(mix,auth.uid(),name,about,cover)
 on conflict(id) do update set title=excluded.title,description=excluded.description,artwork_url=excluded.artwork_url;
 delete from public.playlist_songs where playlist_id=mix;
 insert into public.playlist_songs(playlist_id,song_id,position)
 select mix,id,n-1 from unnest(tracks) with ordinality t(id,n);
end $$;
revoke all on function public.save_mix from public,anon;
grant execute on function public.save_mix to authenticated;
insert into storage.buckets(id,name,public,file_size_limit,allowed_mime_types) values
 ('pulse-art','pulse-art',true,5242880,array['image/jpeg','image/png','image/webp']),
 ('pulse-media','pulse-media',true,52428800,array['audio/mpeg','audio/mp4','audio/ogg'])
 on conflict(id) do nothing;
create policy own_art on storage.objects for all to authenticated
 using(bucket_id='pulse-art' and (storage.foldername(name))[1]=(select auth.uid())::text)
 with check(bucket_id='pulse-art' and (storage.foldername(name))[1]=(select auth.uid())::text);
commit;
