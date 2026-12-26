-- Fictional catalog metadata. No remote media is published by this script.
insert into public.artists(id,name,biography) values('10000000-0000-4000-8000-000000000001','Mira Sol','A producer weaving synth lines into late-night club rhythms.') on conflict do nothing;
insert into public.albums(id,artist_id,title,release_date) values('20000000-0000-4000-8000-000000000001','10000000-0000-4000-8000-000000000001','Event Horizon','2026-01-01') on conflict do nothing;
