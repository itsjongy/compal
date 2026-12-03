-- Stamp locations.updated_at with the server's clock on every insert and
-- update, so a phone with a wrong clock (or a modified app) can't make a
-- location look fresher or older than it is.

create function public.set_updated_at()
returns trigger
language plpgsql
set search_path = ''
as $$
begin
    new.updated_at := now();
    return new;
end;
$$;

create trigger locations_set_updated_at
    before insert or update on public.locations
    for each row execute function public.set_updated_at();
