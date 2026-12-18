-- Migration: admin-created staff / officer accounts.
--
-- Admins can add staff and officers (Registrar, Guidance Counselor, SSC President, ...)
-- from Admin Dashboard > Users, with a role title they type themselves and an access level:
--   * "Can post to everyone" -> role 'staff', staff_can_post = true. Their posts follow the
--                                normal (non-faculty) audience rules, so students see them.
--   * "View only"            -> role 'staff', staff_can_post = false. Reads like a student.
--   * "Faculty-level"        -> role 'faculty' (the typed title goes in profession). Same as any
--                                faculty member, including faculty-only posts.
-- The typed title is stored in users.position. Accounts are created by the
-- create-staff-account Edge Function (service role), already approved.
--
-- Also closes a registration hole: self-registration could insert any role (even 'admin')
-- and status. users_insert_self now only allows what the Register screen actually creates:
-- a pending student or faculty profile.
--
-- Run this ONCE in the Supabase SQL Editor against the live project, then deploy the
-- create-staff-account Edge Function. Safe to re-run.

begin;

alter table public.users add column if not exists position text;
alter table public.users add column if not exists staff_can_post boolean not null default false;

alter table public.users drop constraint if exists users_role_check;
alter table public.users add constraint users_role_check
    check (role in ('admin','faculty','student','organization','live_display','staff'));

-- Who may create announcements/events.
create or replace function public.can_post()
returns boolean
language sql stable security definer set search_path = public
as $$
    select exists (
        select 1 from public.users
        where uid = auth.uid()
          and (role = 'admin'
               or (status = 'approved'
                   and (role in ('faculty','organization')
                        or (role = 'staff' and staff_can_post))))
    );
$$;

-- Only admins may change role, status, the staff title or staff posting rights.
create or replace function public.prevent_privilege_escalation()
returns trigger
language plpgsql security definer set search_path = public
as $$
begin
    if not public.is_admin() then
        if new.role is distinct from old.role
           or new.status is distinct from old.status
           or new.staff_can_post is distinct from old.staff_can_post
           or new.position is distinct from old.position then
            raise exception 'Only admins can change role, status or staff access';
        end if;
    end if;
    return new;
end;
$$;

drop policy if exists "users_insert_self" on public.users;
create policy "users_insert_self"
    on public.users for insert
    to authenticated
    with check (
        auth.uid() = uid
        and role in ('student','faculty')
        and status = 'pending'
        and staff_can_post = false
        and position is null
    );

commit;

notify pgrst, 'reload schema';
