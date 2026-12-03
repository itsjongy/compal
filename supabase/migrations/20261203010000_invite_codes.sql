-- Invite codes.
--
-- Every profile gets a permanent 8-character code (shown as XXXX-XXXX). A
-- friend enters it in the app and the two become friends right away: sharing
-- your code is the consent. Codes use letters and digits that are hard to mix
-- up (no 0/O, 1/I/L), and entry ignores case, spaces and dashes.
--
-- Nobody can read another user's code: the column isn't readable through the
-- API, and each user fetches their own with my_invite_code().

-- ─────────────────────────── code generation ─────────────────────────

create function public.generate_invite_code()
returns text
language plpgsql
volatile
set search_path = ''
as $$
declare
    alphabet constant text := 'ABCDEFGHJKMNPQRSTUVWXYZ23456789';
    code text;
begin
    loop
        code := '';
        for i in 1..8 loop
            code := code || substr(alphabet, 1 + floor(random() * length(alphabet))::int, 1);
        end loop;
        exit when not exists (select 1 from public.profiles where invite_code = code);
    end loop;
    return code;
end;
$$;

alter table public.profiles add column invite_code text;
update public.profiles set invite_code = public.generate_invite_code() where invite_code is null;
alter table public.profiles
    alter column invite_code set not null,
    alter column invite_code set default public.generate_invite_code(),
    add constraint profiles_invite_code_key unique (invite_code);

-- Hide invite codes (and phone numbers) from the API: friends can read each
-- other's name and color, but not these columns.
revoke select on public.profiles from authenticated, anon;
grant select (id, display_name, color, created_at) on public.profiles to authenticated;

-- ───────────────────────────── functions ─────────────────────────────

-- The signed-in user's own invite code.
create function public.my_invite_code()
returns text
language sql
stable
security definer set search_path = ''
as $$
    select invite_code from public.profiles where id = auth.uid();
$$;

-- Replace the signed-in user's code (the old one stops working).
create function public.regenerate_invite_code()
returns text
language plpgsql
security definer set search_path = ''
as $$
declare
    new_code text := public.generate_invite_code();
begin
    if auth.uid() is null then raise exception 'not_authenticated'; end if;
    update public.profiles set invite_code = new_code where id = auth.uid();
    return new_code;
end;
$$;

-- Become friends with the owner of an invite code.
-- Returns the friend's id and name, and whether you were already friends.
-- Raises 'invalid_code' or 'cannot_friend_self'.
create function public.redeem_invite_code(code text)
returns table (friend_id uuid, friend_name text, already_friends boolean)
language plpgsql
security definer set search_path = ''
as $$
declare
    me         uuid := auth.uid();
    normalized text := upper(regexp_replace(coalesce(code, ''), '[^A-Za-z0-9]', '', 'g'));
    owner      public.profiles%rowtype;
    existing   public.friendships%rowtype;
begin
    if me is null then raise exception 'not_authenticated'; end if;

    select * into owner from public.profiles p where p.invite_code = normalized;
    if not found then raise exception 'invalid_code'; end if;
    if owner.id = me then raise exception 'cannot_friend_self'; end if;

    select * into existing from public.friendships f
     where least(f.requester_id, f.addressee_id) = least(me, owner.id)
       and greatest(f.requester_id, f.addressee_id) = greatest(me, owner.id);

    if found and existing.status = 'accepted' then
        return query select owner.id, owner.display_name, true;
        return;
    end if;

    if found then
        update public.friendships
           set status = 'accepted', accepted_at = now()
         where id = existing.id;
    else
        insert into public.friendships (requester_id, addressee_id, status, accepted_at)
        values (owner.id, me, 'accepted', now());
    end if;

    return query select owner.id, owner.display_name, false;
end;
$$;

revoke execute on function public.generate_invite_code()     from public, anon, authenticated;
revoke execute on function public.my_invite_code()           from public, anon;
revoke execute on function public.regenerate_invite_code()   from public, anon;
revoke execute on function public.redeem_invite_code(text)   from public, anon;
grant  execute on function public.my_invite_code()           to authenticated;
grant  execute on function public.regenerate_invite_code()   to authenticated;
grant  execute on function public.redeem_invite_code(text)   to authenticated;

-- ───────────────────────────── realtime ──────────────────────────────

-- Let the app hear about new friends and requests as they happen. Realtime
-- applies the "Read own friendships" policy, so users only get their own rows.
alter publication supabase_realtime add table public.friendships;
