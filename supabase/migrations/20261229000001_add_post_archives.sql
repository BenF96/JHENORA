-- Migration: archives for deleted announcements and events.
--
-- * Deleting a post in the app now sets its status to 'archived' instead of removing the
--   row. RLS already hides archived posts from everyone except admins and the author.
-- * Admins restore posts (back to the status they had) or delete them permanently from
--   Admin Dashboard > Archives.
--
-- Apply this BEFORE releasing the app version that has the Archives page: without it,
-- authors can't delete their posts and the Archives page can't load. Safe to re-run.

alter table public.announcements
    add column if not exists archived_from_status text,
    add column if not exists archived_at bigint,
    add column if not exists archived_by text,
    add column if not exists restored_at bigint;

create index if not exists idx_announcements_archived_at
    on public.announcements(archived_at) where status = 'archived';

alter table public.events
    add column if not exists archived_from_status text,
    add column if not exists archived_at bigint,
    add column if not exists archived_by text,
    add column if not exists restored_at bigint;

create index if not exists idx_events_archived_at
    on public.events(archived_at) where status = 'archived';

-- Deleting a post in the app archives it (status 'archived'): authors may do that to their
-- own posts, but only admins can restore one or change its status any other way. The
-- archive columns are always stamped here, so clients can't set them. A restore sets
-- restored_at = updated_at, which tells the app not to announce it as a new approval.
create or replace function public.prevent_status_change_by_non_admin()
returns trigger
language plpgsql security definer set search_path = public
as $$
declare
    v_now       bigint  := (extract(epoch from clock_timestamp()) * 1000)::bigint;
    v_archiving boolean := new.status = 'archived' and old.status is distinct from 'archived';
    v_restoring boolean := old.status = 'archived' and new.status is distinct from 'archived';
begin
    if not public.is_admin() then
        if (new.status is distinct from old.status and not v_archiving)
           or new.approved_by is distinct from old.approved_by
           or new.approved_at is distinct from old.approved_at then
            raise exception 'Only admins can change approval status';
        end if;
    end if;

    if v_archiving then
        new.archived_from_status := old.status;
        new.archived_at := v_now;
        new.archived_by := (
            select coalesce(nullif(trim(concat_ws(' ', first_name, last_name)), ''), email)
            from public.users where uid = auth.uid());
        new.restored_at := old.restored_at;
    elsif v_restoring then
        new.archived_from_status := null;
        new.archived_at := null;
        new.archived_by := null;
        new.restored_at := v_now;
        new.updated_at := v_now;
    else
        new.archived_from_status := old.archived_from_status;
        new.archived_at := old.archived_at;
        new.archived_by := old.archived_by;
        new.restored_at := old.restored_at;
    end if;
    return new;
end;
$$;

-- Make PostgREST pick up the new columns right away.
notify pgrst, 'reload schema';
