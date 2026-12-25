-- Students attach a photo of their school ID when registering, and admins check it before
-- approving the account.
--
-- IDs are personal data, so they go in their own private "student-ids" bucket (the "campusmate"
-- bucket is publicly readable) at <uid>/school_id.jpg. Only the owner and admins can read one.
-- users.id_image_path holds that path; it is null for faculty and for students who registered
-- before this feature.
--
-- Run this BEFORE releasing the app version that uploads IDs: student registration in that
-- version fails without the bucket and column. Older app versions keep working.
-- Safe to re-run; changes no existing data.

alter table public.users add column if not exists id_image_path text;

-- The submitted ID can't be changed by its owner after registering.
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
           or new.id_image_path is distinct from old.id_image_path then
            raise exception 'Only admins can change role, status, staff access or the submitted ID';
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
        and (id_image_path is null or id_image_path = auth.uid()::text || '/school_id.jpg')
    );

insert into storage.buckets (id, name, public, file_size_limit, allowed_mime_types)
values ('student-ids', 'student-ids', false, 5242880, array['image/jpeg'])
on conflict (id) do update
    set public = false,
        file_size_limit = excluded.file_size_limit,
        allowed_mime_types = excluded.allowed_mime_types;

drop policy if exists "student_ids_select_own_or_admin" on storage.objects;
drop policy if exists "student_ids_insert_own" on storage.objects;
drop policy if exists "student_ids_update_own" on storage.objects;
drop policy if exists "student_ids_delete_admin" on storage.objects;

create policy "student_ids_select_own_or_admin"
    on storage.objects for select
    to authenticated
    using (bucket_id = 'student-ids'
           and (name = auth.uid()::text || '/school_id.jpg' or public.is_admin()));

-- Writable only until the profile row exists (the app uploads the ID first, then creates the
-- profile), so the ID an admin reviews can't be swapped afterwards. Update is needed because a
-- retried registration overwrites the earlier upload.
create policy "student_ids_insert_own"
    on storage.objects for insert
    to authenticated
    with check (bucket_id = 'student-ids'
                and name = auth.uid()::text || '/school_id.jpg'
                and not exists (select 1 from public.users u where u.uid = auth.uid()));

create policy "student_ids_update_own"
    on storage.objects for update
    to authenticated
    using (bucket_id = 'student-ids'
           and name = auth.uid()::text || '/school_id.jpg'
           and not exists (select 1 from public.users u where u.uid = auth.uid()))
    with check (bucket_id = 'student-ids'
                and name = auth.uid()::text || '/school_id.jpg'
                and not exists (select 1 from public.users u where u.uid = auth.uid()));

create policy "student_ids_delete_admin"
    on storage.objects for delete
    to authenticated
    using (bucket_id = 'student-ids' and public.is_admin());
