-- Migration: new posts from non-admins always start as pending.
--
-- The insert policies only check who the author is, so someone with posting rights could
-- call the API directly and insert a post that was already 'approved', skipping review.
-- Existing posts aren't touched. Run after 20261229000001_add_post_archives.sql (it uses
-- the archive columns). Safe to re-run.

-- New posts from non-admins always start as pending, with no approval or archive details,
-- whatever the client sends. Without a signed-in user (SQL Editor, service role) rows are
-- left as given; RLS already stops anonymous API inserts.
create or replace function public.force_new_post_pending()
returns trigger
language plpgsql security definer set search_path = public
as $$
begin
    if auth.uid() is not null and not public.is_admin() then
        new.status := 'pending';
        new.approved_by := null;
        new.approved_at := null;
        new.rejection_reason := null;
        new.archived_from_status := null;
        new.archived_at := null;
        new.archived_by := null;
        new.restored_at := null;
    end if;
    return new;
end;
$$;

drop trigger if exists trg_announcements_force_pending on public.announcements;
create trigger trg_announcements_force_pending
    before insert on public.announcements
    for each row execute function public.force_new_post_pending();

drop trigger if exists trg_events_force_pending on public.events;
create trigger trg_events_force_pending
    before insert on public.events
    for each row execute function public.force_new_post_pending();
