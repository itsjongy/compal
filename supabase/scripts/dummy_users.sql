-- Dummy friends for testing.
--
-- Sample people for testing (anonymous accounts, created if missing):
--   Maya Chen    (San Francisco) - friends with Patrick and David
--   Jordan Lee   (Los Angeles)   - pending request to Patrick
--   Sam Rivera   (Seattle)       - friends with David; pending request to Patrick
--   Riley Brooks (Columbus, OH)  - no connection to Patrick: add them with
--                                  their invite code to test sent requests
--                                  (a re-run cancels any request you sent)
--
-- Riley's invite code:
--   select invite_code from public.profiles where id = '61a3625f-afac-4359-97b6-2d214648ab84';
--
-- This is test data for the shared Supabase project, not a migration: the
-- user ids only exist in that project. Safe to re-run: it resets the dummies
-- to the values below.
--
-- Note: the locations_set_updated_at trigger stamps updated_at with the
-- server time, so every dummy shows as "just now" right after a run (the
-- minutes_ago column below no longer has any effect).
--
-- Run:    supabase db query --remote -f supabase/scripts/dummy_users.sql
-- Find:   select id, raw_user_meta_data->>'name' from auth.users where raw_user_meta_data->>'dummy' = 'true';
-- Remove: delete from auth.users where raw_user_meta_data->>'dummy' = 'true';
--         (cascades to their profiles, locations and friendships)

begin;

create temp table dummies (id uuid, name text, color text, lat float8, lon float8, heading float8, minutes_ago int) on commit drop;
insert into dummies values
    ('77c0e8f3-f22f-407c-a07c-872e6f0c56ac', 'Maya Chen',  '#F77A61', 37.7796, -122.4184,  42, 0),  -- San Francisco (Civic Center)
    ('7be117f9-0c92-4be0-b25d-ff3ef6767c07', 'Jordan Lee', '#857AEB', 34.0522, -118.2437, 228, 2),  -- Los Angeles (downtown)
    ('e4a98390-c7af-4099-af71-ba69b1fe6cdc', 'Sam Rivera', '#3BAD94', 47.6062, -122.3321,  16, 5),   -- Seattle (downtown)
    ('61a3625f-afac-4359-97b6-2d214648ab84', 'Riley Brooks', '#E8B04B', 39.9612, -82.9988, 270, 0); -- Columbus, Ohio (downtown)

-- Create any missing accounts as anonymous users. The on_auth_user_created
-- trigger gives each new account a profile and an invite code.
insert into auth.users (instance_id, id, aud, role, is_anonymous, raw_app_meta_data, raw_user_meta_data, created_at, updated_at)
select '00000000-0000-0000-0000-000000000000', id, 'authenticated', 'authenticated', true,
       '{"provider": "anonymous", "providers": ["anonymous"]}'::jsonb, '{}'::jsonb, now(), now()
  from dummies
on conflict (id) do nothing;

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

-- Friendships between dummies and real people. The dummy is always the
-- requester, so a 'pending' row shows up as an incoming request for the
-- real person. 'none' means no friendship. Each run resets these pairs to
-- the states listed here.
create temp table dummy_links (dummy_id uuid, user_id uuid, status text) on commit drop;
insert into dummy_links values
    -- Patrick (b9a13262-975c-4e6a-89ba-7ca1ae3a8284)
    ('77c0e8f3-f22f-407c-a07c-872e6f0c56ac', 'b9a13262-975c-4e6a-89ba-7ca1ae3a8284', 'accepted'),  -- Maya
    ('7be117f9-0c92-4be0-b25d-ff3ef6767c07', 'b9a13262-975c-4e6a-89ba-7ca1ae3a8284', 'pending'),   -- Jordan
    ('e4a98390-c7af-4099-af71-ba69b1fe6cdc', 'b9a13262-975c-4e6a-89ba-7ca1ae3a8284', 'pending'),   -- Sam
    ('61a3625f-afac-4359-97b6-2d214648ab84', 'b9a13262-975c-4e6a-89ba-7ca1ae3a8284', 'none'),      -- Riley
    -- David (1776e818-a24a-41b3-bfa8-6a7977c92ca7)
    ('77c0e8f3-f22f-407c-a07c-872e6f0c56ac', '1776e818-a24a-41b3-bfa8-6a7977c92ca7', 'accepted'),  -- Maya
    ('e4a98390-c7af-4099-af71-ba69b1fe6cdc', '1776e818-a24a-41b3-bfa8-6a7977c92ca7', 'accepted');  -- Sam

delete from public.friendships f
 using dummy_links l
 where (f.requester_id = l.dummy_id and f.addressee_id = l.user_id)
    or (f.requester_id = l.user_id and f.addressee_id = l.dummy_id);

insert into public.friendships (requester_id, addressee_id, status, accepted_at)
select dummy_id, user_id, status, case when status = 'accepted' then now() end
  from dummy_links
 where status <> 'none';

commit;
