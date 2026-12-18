-- Migration: faculty-only posts + rename the EDUC department to BSED.
--
-- 1. Faculty-only posts
--    Every announcement/event written by a faculty member (author_role = 'faculty') is for
--    faculty only. Students, organizations and the Live Display kiosk never see it. Other
--    faculty see it by the usual audience rule: visibility 'general' = every faculty member,
--    visibility 'department' = faculty of that department. Admins and the author still see
--    everything they did before. Non-faculty posts keep their existing audience rules, so
--    faculty keep seeing student-facing posts for General and their own department.
--
--    author_role is now stamped by the database from the author's real role on insert and
--    can't be changed on update, so a faculty member can't relabel a post to escape the rule.
--
-- 2. EDUC -> BSED
--    departments.name is referenced (without ON UPDATE CASCADE) by users, announcements,
--    events and organizations, so a BSED row is created first, every reference is moved to
--    it, and the old EDUC row is deleted.
--
-- Run this ONCE in the Supabase SQL Editor against the live project. Safe to re-run.

begin;

-- ============================================================
-- 1. Faculty-only posts
-- ============================================================
create or replace function public.is_faculty()
returns boolean
language sql stable security definer set search_path = public
as $$
    select exists (
        select 1 from public.users
        where uid = auth.uid() and role = 'faculty' and status = 'approved'
    );
$$;

create or replace function public.stamp_author_role()
returns trigger
language plpgsql security definer set search_path = public
as $$
begin
    if tg_op = 'INSERT' then
        select role into new.author_role from public.users where uid = new.author_id;
    else
        new.author_role := old.author_role;
    end if;
    return new;
end;
$$;

drop trigger if exists trg_announcements_stamp_author_role on public.announcements;
create trigger trg_announcements_stamp_author_role
    before insert or update on public.announcements
    for each row execute function public.stamp_author_role();

drop trigger if exists trg_events_stamp_author_role on public.events;
create trigger trg_events_stamp_author_role
    before insert or update on public.events
    for each row execute function public.stamp_author_role();

-- Backfill author_role on existing rows from the author's current role (the update trigger
-- would keep the old value, so it is disabled for the backfill).
alter table public.announcements disable trigger trg_announcements_stamp_author_role;
alter table public.announcements disable trigger trg_announcements_prevent_status_change;
update public.announcements a set author_role = u.role
    from public.users u
    where u.uid = a.author_id and a.author_role is distinct from u.role;
alter table public.announcements enable trigger trg_announcements_prevent_status_change;
alter table public.announcements enable trigger trg_announcements_stamp_author_role;

alter table public.events disable trigger trg_events_stamp_author_role;
alter table public.events disable trigger trg_events_prevent_status_change;
update public.events e set author_role = u.role
    from public.users u
    where u.uid = e.author_id and e.author_role is distinct from u.role;
alter table public.events enable trigger trg_events_prevent_status_change;
alter table public.events enable trigger trg_events_stamp_author_role;

create index if not exists idx_announcements_author_role on public.announcements(author_role);
create index if not exists idx_events_author_role on public.events(author_role);

drop policy if exists "announcements_select" on public.announcements;
create policy "announcements_select"
    on public.announcements for select
    to authenticated
    using (
        public.is_admin()
        or author_id = auth.uid()
        or (status = 'approved' and author_role is distinct from 'faculty' and (
                public.is_display()
                or visibility = 'general'
                or department = public.current_department()))
        or (status = 'approved' and author_role = 'faculty' and public.is_faculty() and (
                visibility = 'general'
                or department = public.current_department()))
    );

drop policy if exists "events_select" on public.events;
create policy "events_select"
    on public.events for select
    to authenticated
    using (
        public.is_admin()
        or author_id = auth.uid()
        or (status = 'approved' and author_role is distinct from 'faculty' and (
                public.is_display()
                or visibility = 'general'
                or department = public.current_department()))
        or (status = 'approved' and author_role = 'faculty' and public.is_faculty() and (
                visibility = 'general'
                or department = public.current_department()))
    );

-- ============================================================
-- 2. EDUC -> BSED
-- ============================================================
insert into public.departments (name, code, description, color_hex, logo_url, created_at)
select 'BSED', 'BSED', 'Bachelor of Secondary Education', color_hex, logo_url, created_at
from public.departments where name = 'EDUC'
on conflict (name) do nothing;

-- Fresh project without an EDUC row: still make sure BSED exists.
insert into public.departments (name, code, description, color_hex, created_at)
values ('BSED', 'BSED', 'Bachelor of Secondary Education', '#FF9500',
        extract(epoch from now())::bigint * 1000)
on conflict (name) do nothing;

-- Moving a post to BSED is a plain data fix, not an author edit: skip the triggers that
-- guard author-driven updates.
alter table public.announcements disable trigger trg_announcements_prevent_status_change;
alter table public.events disable trigger trg_events_prevent_status_change;
alter table public.users disable trigger trg_users_prevent_privilege_escalation;

update public.users         set department = 'BSED' where department = 'EDUC';
update public.announcements set department = 'BSED' where department = 'EDUC';
update public.events        set department = 'BSED' where department = 'EDUC';
update public.organizations set department = 'BSED' where department = 'EDUC';

alter table public.users enable trigger trg_users_prevent_privilege_escalation;
alter table public.events enable trigger trg_events_prevent_status_change;
alter table public.announcements enable trigger trg_announcements_prevent_status_change;

delete from public.departments where name = 'EDUC';

commit;
