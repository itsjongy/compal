-- Invite codes send a friend request instead of adding the friend right away.
--
-- Entering someone's code creates a pending request from you to them. You see
-- it as "Pending" and they see it under Friend requests, where they accept or
-- decline it. If they had already sent you a request, entering their code
-- accepts it (you both asked).
--
-- redeem_invite_code() now also returns `outcome`:
--   'request_sent'       a new request was sent to the code's owner
--   'already_requested'  you had already sent them a request (still pending)
--   'already_friends'    you're already friends
--   'accepted'           they had sent you a request; now you're friends
-- `already_friends` is kept so older app builds still decode the result.

drop function public.redeem_invite_code(text);

create function public.redeem_invite_code(code text)
returns table (friend_id uuid, friend_name text, already_friends boolean, outcome text)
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

    if not found then
        insert into public.friendships (requester_id, addressee_id, status)
        values (me, owner.id, 'pending');
        return query select owner.id, owner.display_name, false, 'request_sent';
    elsif existing.status = 'accepted' then
        return query select owner.id, owner.display_name, true, 'already_friends';
    elsif existing.requester_id = me then
        return query select owner.id, owner.display_name, false, 'already_requested';
    else
        update public.friendships
           set status = 'accepted', accepted_at = now()
         where id = existing.id;
        return query select owner.id, owner.display_name, false, 'accepted';
    end if;
end;
$$;

revoke execute on function public.redeem_invite_code(text) from public, anon;
grant  execute on function public.redeem_invite_code(text) to authenticated;
