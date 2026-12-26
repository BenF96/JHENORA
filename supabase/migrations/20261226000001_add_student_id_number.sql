-- Saves the student ID number (YYYY-CAJ-XXX) the app reads from the school ID at registration,
-- and allows only one account per number.
--
-- users.student_id_number is null for non-students, for students who registered before this
-- feature, and for registrations from older app versions (which keep working).
--
-- Run this BEFORE releasing the app version that sends the number: student registration in that
-- version fails without it. Requires 20261225000001_add_student_id_upload.sql.
-- Safe to re-run; changes no existing data.

alter table public.users add column if not exists student_id_number text;

alter table public.users drop constraint if exists users_student_id_number_format;
alter table public.users add constraint users_student_id_number_format
    check (student_id_number ~ '^20[0-9]{2}-CAJ-[0-9]{3}$');

-- Rejected accounts don't count: otherwise someone registering with another student's ID would
-- lock that student out even after an admin turned them down.
create unique index if not exists users_student_id_number_key
    on public.users (student_id_number)
    where status <> 'rejected';

-- Lets the app refuse a used ID before it creates a login. Callable while signed out, so it only
-- answers yes or no; the unique index above is what enforces the rule.
create or replace function public.is_student_id_available(p_number text)
returns boolean
language sql stable security definer set search_path = public
as $$
    select not exists (
        select 1 from public.users
        where student_id_number = p_number and status <> 'rejected'
    );
$$;

revoke execute on function public.is_student_id_available(text) from public;
grant execute on function public.is_student_id_available(text) to anon, authenticated;

-- The number can't be changed by its owner after registering.
create or replace function public.prevent_privilege_escalation()
returns trigger
language plpgsql security definer set search_path = public
as $$
begin
    if not public.is_admin() then
        if new.role is distinct from old.role
           or new.status is distinct from old.status
           or new.staff_can_post is distinct from old.staff_can_post
           or new.position is distinct from old.position
           or new.student_id_number is distinct from old.student_id_number
           or new.id_image_path is distinct from old.id_image_path then
            raise exception 'Only admins can change role, status, staff access or the submitted ID';
        end if;
    end if;
    return new;
end;
$$;

-- Only students have a number.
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
        and (student_id_number is null or role = 'student')
        and (id_image_path is null or id_image_path = auth.uid()::text || '/school_id.jpg')
    );
