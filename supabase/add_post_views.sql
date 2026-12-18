-- Migration: view counts for announcements and events.
--
-- * post_views records one row per (post, viewer): a view count is the number of distinct
--   people who opened the post, not raw opens, so reopening or refreshing doesn't inflate it.
--   The author's own views and the Live Display kiosk don't count.
-- * The count is NOT stored on the announcements/events rows. Updating those rows would fire
--   the author's realtime subscription (RealtimeService), which re-sends the "approved"
--   notification on every update. Instead, view_count is a PostgREST computed column:
--   the app selects it with `select=*,view_count`.
-- * record_post_view() is how the app records a view. It runs as the caller, so it can only
--   record views of approved posts the caller is allowed to read (RLS on the post tables).
--
-- Run this ONCE in the Supabase SQL Editor against the live project. Safe to re-run.

create table if not exists public.post_views (
    post_type  text not null check (post_type in ('announcement','event')),
    post_id    uuid not null,
    user_id    uuid not null references public.users(uid) on delete cascade,
    viewed_at  bigint not null default (extract(epoch from now())::bigint * 1000),
    primary key (post_type, post_id, user_id)
);

create index if not exists idx_post_views_post on public.post_views(post_type, post_id);

alter table public.post_views enable row level security;

drop policy if exists "post_views_insert_own" on public.post_views;
drop policy if exists "post_views_select_own_or_admin" on public.post_views;

create policy "post_views_insert_own"
    on public.post_views for insert
    to authenticated
    with check (user_id = auth.uid());

create policy "post_views_select_own_or_admin"
    on public.post_views for select
    to authenticated
    using (user_id = auth.uid() or public.is_admin());

-- Clean up a post's views when the post is deleted (post_id can point at either table, so
-- this can't be a foreign key).
create or replace function public.delete_post_views()
returns trigger
language plpgsql security definer set search_path = public
as $$
begin
    delete from public.post_views
    where post_type = tg_argv[0] and post_id = old.id;
    return old;
end;
$$;

drop trigger if exists trg_announcements_delete_views on public.announcements;
create trigger trg_announcements_delete_views
    after delete on public.announcements
    for each row execute function public.delete_post_views('announcement');

drop trigger if exists trg_events_delete_views on public.events;
create trigger trg_events_delete_views
    after delete on public.events
    for each row execute function public.delete_post_views('event');

-- Total viewers of one post. security definer so the count includes everyone's views, not
-- just the caller's own post_views row (which is all RLS would let them read).
create or replace function public.post_view_total(p_post_type text, p_post_id uuid)
returns bigint
language sql stable security definer set search_path = public
as $$
    select count(*) from public.post_views
    where post_type = p_post_type and post_id = p_post_id;
$$;

-- Computed columns: `select=*,view_count` on /announcements and /events.
create or replace function public.view_count(public.announcements)
returns bigint
language sql stable set search_path = public
as $$
    select public.post_view_total('announcement', $1.id);
$$;

create or replace function public.view_count(public.events)
returns bigint
language sql stable set search_path = public
as $$
    select public.post_view_total('event', $1.id);
$$;

-- Records that the caller viewed a post and returns its view count (null if the caller
-- can't see the post or it isn't approved). Runs as the caller, so the visibility check
-- below goes through the posts' RLS policies.
create or replace function public.record_post_view(p_post_type text, p_post_id uuid)
returns bigint
language plpgsql security invoker set search_path = public
as $$
declare
    v_author uuid;
begin
    if p_post_type = 'announcement' then
        select author_id into v_author from public.announcements
        where id = p_post_id and status = 'approved';
    elsif p_post_type = 'event' then
        select author_id into v_author from public.events
        where id = p_post_id and status = 'approved';
    else
        return null;
    end if;

    if v_author is null then
        return null;
    end if;

    if v_author <> auth.uid() and not public.is_display() then
        insert into public.post_views (post_type, post_id, user_id)
        values (p_post_type, p_post_id, auth.uid())
        on conflict do nothing;
    end if;

    return public.post_view_total(p_post_type, p_post_id);
end;
$$;

grant execute on function public.record_post_view(text, uuid) to authenticated;

-- Make PostgREST pick up the new computed columns / function right away.
notify pgrst, 'reload schema';
