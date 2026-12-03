-- Dummy friends for testing.
--
-- Turns three leftover anonymous test accounts into sample friends of Patrick
-- (b9a13262-975c-4e6a-89ba-7ca1ae3a8284, created on his iPhone):
--   Maya Chen   - accepted friend
--   Jordan Lee  - accepted friend
--   Sam Rivera  - pending request sent to Patrick
--
-- This is test data for the shared Supabase project, not a migration: the
-- user ids only exist in that project. Safe to re-run: it resets the dummies
-- to the values below.
--
-- Run:    supabase db query --remote -f supabase/scripts/dummy_users.sql
-- Find:   select id, raw_user_meta_data->>'name' from auth.users where raw_user_meta_data->>'dummy' = 'true';
-- Remove: delete from auth.users where raw_user_meta_data->>'dummy' = 'true';
--         (cascades to their profiles, locations and friendships)

begin;

create temp table dummies (id uuid, name text, color text, lat float8, lon float8, heading float8, minutes_ago int, friendship text) on commit drop;
insert into dummies values
    ('77c0e8f3-f22f-407c-a07c-872e6f0c56ac', 'Maya Chen',  '#F77A61', 37.7796, -122.4184,  42, 0, 'accepted'),  -- San Francisco (Civic Center)
    ('7be117f9-0c92-4be0-b25d-ff3ef6767c07', 'Jordan Lee', '#857AEB', 34.0522, -118.2437, 228, 2, 'accepted'),  -- Los Angeles (downtown)
    ('e4a98390-c7af-4099-af71-ba69b1fe6cdc', 'Sam Rivera', '#3BAD94', 40.7580,  -73.9855,  16, 5, 'pending');   -- New York (Times Square)

-- Tag the accounts so they're easy to find and remove later.
update auth.users u
   set raw_user_meta_data = jsonb_build_object('dummy', true, 'name', d.name)
  from dummies d
 where u.id = d.id;

-- Create the profile if it's missing (e.g. the row was deleted in the Table
-- Editor, which leaves the account itself in place), or update it.
insert into public.profiles (id, display_name, color)
select id, name, color from dummies
on conflict (id) do update
   set display_name = excluded.display_name,
       color        = excluded.color;

insert into public.locations (user_id, latitude, longitude, heading, accuracy, updated_at)
select id, lat, lon, heading, 10, now() - make_interval(mins => minutes_ago)
  from dummies
on conflict (user_id) do update
   set latitude   = excluded.latitude,
       longitude  = excluded.longitude,
       heading    = excluded.heading,
       accuracy   = excluded.accuracy,
       updated_at = excluded.updated_at;

-- Reset each dummy's friendship with Patrick. The dummy is the requester, so
-- for Sam the pending request shows up as incoming for Patrick.
delete from public.friendships f
 using dummies d
 where (f.requester_id = d.id and f.addressee_id = 'b9a13262-975c-4e6a-89ba-7ca1ae3a8284')
    or (f.addressee_id = d.id and f.requester_id = 'b9a13262-975c-4e6a-89ba-7ca1ae3a8284');

insert into public.friendships (requester_id, addressee_id, status, accepted_at)
select id, 'b9a13262-975c-4e6a-89ba-7ca1ae3a8284', friendship,
       case when friendship = 'accepted' then now() end
  from dummies;

commit;
