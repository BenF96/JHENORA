-- Caps announcement and event titles at 150 characters.
--
-- Context: a very long title could run past the bottom of a Live Display card, so the
-- create/edit forms now limit titles to 150 characters (Constants.MAX_TITLE_LENGTH).
-- This enforces the same limit in the database, so it holds for every client.
--
-- Existing rows are left alone: the check runs only when a title is inserted or
-- changed, never on other updates (approving, editing the description, ...).
--
-- Safe to run against an existing project: idempotent, changes no data.

-- Titles are capped at 150 characters so they always fit a Live Display card
-- (mirrors Constants.MAX_TITLE_LENGTH). Checked only when a title is created or
-- changed, so an older, longer title doesn't block approving or editing other
-- fields of that post: it just has to be shortened the next time it's edited.
create or replace function public.enforce_title_length()
returns trigger
language plpgsql set search_path = public
as $$
begin
    if (tg_op = 'INSERT' or new.title is distinct from old.title)
       and char_length(new.title) > 150 then
        raise exception 'Title must be 150 characters or fewer'
            using errcode = 'check_violation';
    end if;
    return new;
end;
$$;

drop trigger if exists trg_announcements_title_length on public.announcements;
create trigger trg_announcements_title_length
    before insert or update of title on public.announcements
    for each row execute function public.enforce_title_length();

drop trigger if exists trg_events_title_length on public.events;
create trigger trg_events_title_length
    before insert or update of title on public.events
    for each row execute function public.enforce_title_length();
