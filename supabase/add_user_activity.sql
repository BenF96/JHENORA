-- Migration: user activity log (Admin Dashboard > Activity).
--
-- A timeline of what people do in the app, for admins to monitor students: logins,
-- logouts, and every time someone opens an announcement or event (unlike post_views,
-- which keeps only one row per person per post for the view count).
--
-- Integrity: clients can't write user_activity directly (no INSERT policy). Rows come
-- only from the security-definer functions below, which always log the caller
-- (auth.uid()), take post titles from the posts themselves, and only log a view the
-- caller is proven to have made (a post_views row, which RLS only lets them insert for
-- posts they can see). Admins and Live Display accounts aren't logged. A repeat of the
-- same action within a short window is collapsed, so a screen rotation or quick
-- reopen doesn't flood the log.
--
-- Requires add_post_views.sql. Run this ONCE in the Supabase SQL Editor (or via
-- `supabase db push`). Safe to re-run.

create table if not exists public.user_activity (
    id            bigint generated always as identity primary key,
    user_id       uuid not null references public.users(uid) on delete cascade,
    action        text not null check (action in ('login','logout','view_announcement','view_event')),
    target_id     uuid,
    target_title  text,
    created_at    bigint not null default (extract(epoch from now())::bigint * 1000)
);

create index if not exists idx_user_activity_created_at on public.user_activity(created_at desc);
create index if not exists idx_user_activity_user on public.user_activity(user_id, created_at desc);

alter table public.user_activity enable row level security;

drop policy if exists "user_activity_select_admin" on public.user_activity;
create policy "user_activity_select_admin"
    on public.user_activity for select
    to authenticated
    using (public.is_admin());

-- post_views rows prove a view: only allow one for an approved post the caller can see
-- (the subqueries run under the caller's RLS on announcements/events).
drop policy if exists "post_views_insert_own" on public.post_views;
create policy "post_views_insert_own"
    on public.post_views for insert
    to authenticated
    with check (
        user_id = auth.uid()
        and (
            (post_type = 'announcement' and exists (
                select 1 from public.announcements a where a.id = post_id and a.status = 'approved'))
            or (post_type = 'event' and exists (
                select 1 from public.events e where e.id = post_id and e.status = 'approved'))
        )
    );

-- Whether the caller's actions are logged at all.
create or replace function public.activity_is_logged()
returns boolean
language sql stable security definer set search_path = public
as $$
    select exists (
        select 1 from public.users
        where uid = auth.uid() and role not in ('admin','live_display')
    );
$$;

-- Logs the caller's login or logout.
create or replace function public.log_activity(p_action text)
returns void
language plpgsql security definer set search_path = public
as $$
declare
    v_now bigint := extract(epoch from now())::bigint * 1000;
begin
    if auth.uid() is null or p_action not in ('login','logout') then
        return;
    end if;
    if not public.activity_is_logged() then
        return;
    end if;
    -- Collapse duplicates within a minute (double taps, retries).
    if exists (select 1 from public.user_activity
               where user_id = auth.uid() and action = p_action
                 and created_at > v_now - 60 * 1000) then
        return;
    end if;
    insert into public.user_activity (user_id, action, created_at)
    values (auth.uid(), p_action, v_now);
end;
$$;

-- Logs that the caller opened a post. Only succeeds when the caller has a post_views row
-- for it (see record_post_view), i.e. they really could see the post.
create or replace function public.log_view_activity(p_post_type text, p_post_id uuid)
returns void
language plpgsql security definer set search_path = public
as $$
declare
    v_now bigint := extract(epoch from now())::bigint * 1000;
    v_action text;
    v_title text;
begin
    if auth.uid() is null or not public.activity_is_logged() then
        return;
    end if;
    if not exists (select 1 from public.post_views
                   where user_id = auth.uid() and post_type = p_post_type and post_id = p_post_id) then
        return;
    end if;

    if p_post_type = 'announcement' then
        v_action := 'view_announcement';
        select title into v_title from public.announcements where id = p_post_id;
    elsif p_post_type = 'event' then
        v_action := 'view_event';
        select title into v_title from public.events where id = p_post_id;
    else
        return;
    end if;

    -- Reopening the same post within 5 minutes is one visit.
    if exists (select 1 from public.user_activity
               where user_id = auth.uid() and action = v_action and target_id = p_post_id
                 and created_at > v_now - 5 * 60 * 1000) then
        return;
    end if;

    insert into public.user_activity (user_id, action, target_id, target_title, created_at)
    values (auth.uid(), v_action, p_post_id, v_title, v_now);
end;
$$;

-- record_post_view (from add_post_views.sql), now also writing the activity log and no
-- longer counting admins (who open posts to moderate them) as viewers.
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

    -- Authors, admins and the Live Display don't count as viewers.
    if v_author <> auth.uid() and not public.is_display() and not public.is_admin() then
        insert into public.post_views (post_type, post_id, user_id)
        values (p_post_type, p_post_id, auth.uid())
        on conflict do nothing;
        perform public.log_view_activity(p_post_type, p_post_id);
    end if;

    return public.post_view_total(p_post_type, p_post_id);
end;
$$;

grant execute on function public.log_activity(text) to authenticated;
grant execute on function public.log_view_activity(text, uuid) to authenticated;
grant execute on function public.record_post_view(text, uuid) to authenticated;

notify pgrst, 'reload schema';
