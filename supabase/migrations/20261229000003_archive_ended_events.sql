-- Migration: approved events move to the archives by themselves once they end.
--
-- * Every 5 minutes the database archives approved events that are over. Nothing is deleted:
--   admins find them in Admin Dashboard > Archives, where they can restore them or delete
--   them permanently. The first run also archives events that ended before this migration.
-- * An event without an end date is over when its start day ends (Philippine time).
-- * An ended event an admin restores stays restored, unless it's given a new date later
--   than the restore, in which case it's archived again once that passes.
--
-- Run after 20261229000002_force_new_posts_pending.sql. Safe to re-run. Works with app
-- versions that already have the Archives page.

create extension if not exists pg_cron;

-- Same as in 20261229000001_add_post_archives.sql, except that posts archived without a
-- signed-in user (the scheduled job below) are recorded as archived by "System".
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
        if auth.uid() is null then
            new.archived_by := 'System';
        else
            new.archived_by := (
                select coalesce(nullif(trim(concat_ws(' ', first_name, last_name)), ''), email)
                from public.users where uid = auth.uid());
        end if;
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

-- When an event is over (epoch ms): its end date, or the end of its start day (Philippine
-- time) if it has none. Null if it has no dates at all. The app stores 0 for an unset date.
create or replace function public.event_ends_at(p_start bigint, p_end bigint)
returns bigint
language sql stable set search_path = public
as $$
    select case
        when p_end > 0 then greatest(p_end, p_start)
        when p_start > 0 then (extract(epoch from
            (date_trunc('day', to_timestamp(p_start / 1000.0) at time zone 'Asia/Manila')
                + interval '1 day') at time zone 'Asia/Manila') * 1000)::bigint
    end;
$$;

-- Archives approved events that are over, except those an admin restored after they ended.
-- Returns how many it archived. Only the scheduled job runs it; clients can't call it.
create or replace function public.archive_ended_events()
returns integer
language plpgsql set search_path = public
as $$
declare
    v_now   bigint := (extract(epoch from clock_timestamp()) * 1000)::bigint;
    v_count integer;
begin
    update public.events
    set status = 'archived'
    where status = 'approved'
      and public.event_ends_at(start_date, end_date) < v_now
      and (restored_at is null or restored_at < public.event_ends_at(start_date, end_date));
    get diagnostics v_count = row_count;
    return v_count;
end;
$$;

revoke execute on function public.archive_ended_events() from public, anon, authenticated;

-- Scheduling under an existing name replaces that job.
select cron.schedule('archive-ended-events', '*/5 * * * *', 'select public.archive_ended_events()');
