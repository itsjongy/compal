-- Compal: initial schema
-- Run once in the Supabase dashboard: SQL Editor → New query → paste → Run.
--
-- Tables
--   profiles     one row per user, created automatically on sign-up
--   friendships  friend requests and accepted friendships
--   locations    each user's latest position (one row per user)
--
-- Security: Row Level Security is on for every table.
--   * You can read your own profile, plus profiles of people you have a
--     friendship row with (pending or accepted).
--   * You can read locations only for yourself and accepted friends.
--   * You can write only your own profile and location.
--   * Friendships change only through the functions at the bottom
--     (send / accept / remove), so nobody can forge an "accepted" row.

-- ───────────────────────────── profiles ─────────────────────────────

create table public.profiles (
    id           uuid primary key references auth.users (id) on delete cascade,
    display_name text not null default '',
    phone        text unique,              -- digits only, e.g. 15551234567
    color        text not null default '#F77A61',
    created_at   timestamptz not null default now()
);

alter table public.profiles enable row level security;

-- Create a profile automatically when someone signs up.
create function public.handle_new_user()
returns trigger
language plpgsql
security definer set search_path = ''
as $$
begin
    insert into public.profiles (id, phone)
    values (new.id, nullif(regexp_replace(coalesce(new.phone, ''), '\D', '', 'g'), ''));
    return new;
end;
$$;

create trigger on_auth_user_created
    after insert on auth.users
    for each row execute function public.handle_new_user();

-- ──────────────────────────── friendships ───────────────────────────

create table public.friendships (
    id           uuid primary key default gen_random_uuid(),
    requester_id uuid not null references public.profiles (id) on delete cascade,
    addressee_id uuid not null references public.profiles (id) on delete cascade,
    status       text not null default 'pending' check (status in ('pending', 'accepted')),
    created_at   timestamptz not null default now(),
    accepted_at  timestamptz,
    check (requester_id <> addressee_id)
);

-- Only one friendship per pair, whichever direction it was sent.
create unique index friendships_pair_idx
    on public.friendships (least(requester_id, addressee_id), greatest(requester_id, addressee_id));

alter table public.friendships enable row level security;

create policy "Read own friendships"
    on public.friendships for select to authenticated
    using ((select auth.uid()) in (requester_id, addressee_id));

-- True when the two users have an accepted friendship.
create function public.are_friends(a uuid, b uuid)
returns boolean
language sql stable
security definer set search_path = ''
as $$
    select exists (
        select 1 from public.friendships f
        where f.status = 'accepted'
          and least(f.requester_id, f.addressee_id) = least(a, b)
          and greatest(f.requester_id, f.addressee_id) = greatest(a, b)
    );
$$;

-- True when the two users have any friendship row (pending or accepted).
create function public.has_friendship(a uuid, b uuid)
returns boolean
language sql stable
security definer set search_path = ''
as $$
    select exists (
        select 1 from public.friendships f
        where least(f.requester_id, f.addressee_id) = least(a, b)
          and greatest(f.requester_id, f.addressee_id) = greatest(a, b)
    );
$$;

-- Profile policies (defined here because they use has_friendship).
create policy "Read own and connected profiles"
    on public.profiles for select to authenticated
    using (id = (select auth.uid()) or public.has_friendship((select auth.uid()), id));

create policy "Update own profile"
    on public.profiles for update to authenticated
    using (id = (select auth.uid()))
    with check (id = (select auth.uid()));

-- Don't let clients change their phone directly; it comes from auth.
revoke update on public.profiles from authenticated;
grant update (display_name, color) on public.profiles to authenticated;

-- ───────────────────────────── locations ────────────────────────────

create table public.locations (
    user_id    uuid primary key references public.profiles (id) on delete cascade,
    latitude   double precision not null check (latitude between -90 and 90),
    longitude  double precision not null check (longitude between -180 and 180),
    heading    double precision,
    accuracy   double precision,
    updated_at timestamptz not null default now()
);

alter table public.locations enable row level security;

create policy "Read own and friends' locations"
    on public.locations for select to authenticated
    using (user_id = (select auth.uid()) or public.are_friends((select auth.uid()), user_id));

create policy "Insert own location"
    on public.locations for insert to authenticated
    with check (user_id = (select auth.uid()));

create policy "Update own location"
    on public.locations for update to authenticated
    using (user_id = (select auth.uid()))
    with check (user_id = (select auth.uid()));

create policy "Delete own location"
    on public.locations for delete to authenticated
    using (user_id = (select auth.uid()));

-- Live updates: the app subscribes to changes on this table.
-- Realtime respects the select policy above, so you only hear about friends.
alter publication supabase_realtime add table public.locations;

-- ──────────────────────── friendship functions ──────────────────────

-- Send a request to the user with this phone number.
-- Returns the friendship id. Raises 'user_not_found' if nobody has that number
-- (the app can then fall back to texting an invite).
create function public.send_friend_request(phone_number text)
returns uuid
language plpgsql
security definer set search_path = ''
as $$
declare
    me      uuid := auth.uid();
    target  uuid;
    digits  text := regexp_replace(phone_number, '\D', '', 'g');
    result  uuid;
begin
    if me is null then raise exception 'not_authenticated'; end if;

    -- Treat 10-digit numbers as US numbers (add the leading 1).
    if length(digits) = 10 then digits := '1' || digits; end if;

    select id into target from public.profiles where phone = digits;
    if target is null then raise exception 'user_not_found'; end if;
    if target = me then raise exception 'cannot_friend_self'; end if;

    -- If they already sent me a request, accept it instead.
    update public.friendships
       set status = 'accepted', accepted_at = now()
     where requester_id = target and addressee_id = me and status = 'pending'
    returning id into result;
    if result is not null then return result; end if;

    insert into public.friendships (requester_id, addressee_id)
    values (me, target)
    on conflict do nothing
    returning id into result;

    if result is null then
        select id into result from public.friendships
         where least(requester_id, addressee_id) = least(me, target)
           and greatest(requester_id, addressee_id) = greatest(me, target);
    end if;
    return result;
end;
$$;

-- Accept a pending request that was sent to me.
create function public.accept_friend_request(friendship_id uuid)
returns void
language plpgsql
security definer set search_path = ''
as $$
begin
    update public.friendships
       set status = 'accepted', accepted_at = now()
     where id = friendship_id
       and addressee_id = auth.uid()
       and status = 'pending';
    if not found then raise exception 'request_not_found'; end if;
end;
$$;

-- Decline a request, cancel one I sent, or unfriend.
create function public.remove_friendship(friendship_id uuid)
returns void
language plpgsql
security definer set search_path = ''
as $$
begin
    delete from public.friendships
     where id = friendship_id
       and auth.uid() in (requester_id, addressee_id);
end;
$$;

-- Only signed-in users may call these functions.
revoke execute on function public.send_friend_request(text)  from public, anon;
revoke execute on function public.accept_friend_request(uuid) from public, anon;
revoke execute on function public.remove_friendship(uuid)     from public, anon;
revoke execute on function public.are_friends(uuid, uuid)     from public, anon;
revoke execute on function public.has_friendship(uuid, uuid)  from public, anon;
grant execute on function public.send_friend_request(text)  to authenticated;
grant execute on function public.accept_friend_request(uuid) to authenticated;
grant execute on function public.remove_friendship(uuid)     to authenticated;
grant execute on function public.are_friends(uuid, uuid)     to authenticated;
grant execute on function public.has_friendship(uuid, uuid)  to authenticated;
