-- CampusMate database schema for Supabase (Postgres)
-- Generated to match the JSON field names produced by the Android app's Gson
-- FieldNamingPolicy.LOWER_CASE_WITH_UNDERSCORES (see SupabaseManager.java) and
-- the @SerializedName overrides on the model classes.
--
-- How to use:
--   1. Open your Supabase project -> SQL Editor -> New query.
--   2. Paste this whole file and run it once, top to bottom.
--   3. In Authentication -> Providers -> Email, turn OFF "Confirm email"
--      (registration inserts the profile row immediately using the session
--      returned by sign-up; if email confirmation is required, sign-up
--      returns no session/access-token yet and the insert below would be
--      rejected by RLS).
--   4. In Storage, this script creates a public bucket named "campusmate".

-- ============================================================
-- Extensions
-- ============================================================
create extension if not exists pgcrypto; -- gen_random_uuid()
create extension if not exists pg_cron;  -- archive_ended_events() schedule

-- ============================================================
-- departments
-- ============================================================
create table if not exists public.departments (
    id          uuid primary key default gen_random_uuid(),
    name        text not null unique,
    code        text not null unique,
    description text,
    color_hex   text,
    logo_url    text,   -- department logo in the campusmate bucket; '' = none
    created_at  bigint not null
);

alter table public.departments add column if not exists logo_url text;

create index if not exists idx_departments_name on public.departments(name);
create index if not exists idx_departments_code on public.departments(code);

-- Seed departments
insert into public.departments (name, code, description, color_hex, created_at)
values ('BSIT', 'BSIT', 'Bachelor of Science in Information Technology', '#007AFF', extract(epoch from now())::bigint * 1000),
       ('BTLED', 'BTLED', 'Bachelor of Technology and Livelihood Education', '#34C759', extract(epoch from now())::bigint * 1000),
       ('BSED', 'BSED', 'Bachelor of Secondary Education', '#FF9500', extract(epoch from now())::bigint * 1000),
       ('General', 'GEN', 'Campus-wide (all departments)', '#8E8E93', extract(epoch from now())::bigint * 1000)
on conflict (name) do update set
    code = excluded.code,
    description = coalesce(public.departments.description, excluded.description),
    color_hex = excluded.color_hex;

-- ============================================================
-- users
-- Mirrors com.campus.campusmate.models.User
-- uid is the same id as the matching auth.users row (Supabase Auth is the
-- real login mechanism; this table holds the profile RLS reads role/status
-- from).
-- ============================================================
create table if not exists public.users (
    uid                       uuid primary key references auth.users(id) on delete cascade,
    email                     text not null unique,
    role                      text not null check (role in ('admin','faculty','student','organization','live_display','staff')),
    first_name                text,
    middle_name               text,
    last_name                 text,
    department                text references public.departments(name),
    profile_image_url         text,
    status                    text not null default 'pending' check (status in ('pending','approved','rejected')),
    email_verified            boolean not null default false,
    created_at                bigint not null,
    updated_at                bigint,

    -- student-only
    block                     text,
    year_level                text check (year_level in ('1st Year','2nd Year','3rd Year','4th Year')),
    address                   text,
    -- school ID photo in the private student-ids bucket (see migrations/20261225000001_add_student_id_upload.sql)
    id_image_path             text,
    -- YYYY-CAJ-XXX, read from that ID (see migrations/20261226000001_add_student_id_number.sql)
    student_id_number         text constraint users_student_id_number_format
                                  check (student_id_number ~ '^20[0-9]{2}-CAJ-[0-9]{3}$'),

    -- faculty-only
    profession                text,

    -- organization-only
    organization_name         text,
    organization_description  text,
    organization_id           text,

    -- staff-only (admin-created; see migrations/20261218000003_add_staff_accounts.sql): the admin-typed title
    -- (e.g. Registrar) and whether this staff account may post
    position                  text,
    staff_can_post            boolean not null default false
);

create index if not exists idx_users_role on public.users(role);
create index if not exists idx_users_status on public.users(status);
-- One account per student ID. Rejected accounts don't count, so a wrongly used ID is freed.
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

-- ============================================================
-- announcements
-- Mirrors com.campus.campusmate.models.Announcement
-- ============================================================
create table if not exists public.announcements (
    id                uuid primary key default gen_random_uuid(),
    title             text not null,
    what              text,
    who               text,
    when_info         text,
    where_info        text,
    why               text,
    additional_info   text,
    image_url         text,
    author_id         uuid not null references public.users(uid) on delete cascade,
    author_name       text,
    author_role       text,
    department        text references public.departments(name),
    visibility        text not null default 'general' check (visibility in ('general','department')),
    status            text not null default 'pending' check (status in ('pending','approved','rejected','archived')),
    priority          text not null default 'normal' check (priority in ('normal','high','urgent')),
    category          text,
    rejection_reason  text,
    approved_by       text,
    -- Real, structured date/time the announcement is about (set via a date/time
    -- picker, unlike the free-text when_info) — drives Live Display's time-bomb
    -- expiry; unset (null) falls back to a fixed age cutoff from created_at.
    event_date        bigint,
    -- Set by prevent_status_change_by_non_admin() when the post is archived (deleted in the app).
    archived_from_status text,
    archived_at       bigint,
    archived_by       text,
    restored_at       bigint,
    created_at        bigint not null,
    updated_at        bigint,
    approved_at       bigint
);

create index if not exists idx_announcements_status on public.announcements(status);
create index if not exists idx_announcements_visibility on public.announcements(visibility);
create index if not exists idx_announcements_department on public.announcements(department);
create index if not exists idx_announcements_author on public.announcements(author_id);
create index if not exists idx_announcements_author_role on public.announcements(author_role);
create index if not exists idx_announcements_created_at on public.announcements(created_at);
create index if not exists idx_announcements_archived_at on public.announcements(archived_at) where status = 'archived';

-- ============================================================
-- events
-- Mirrors com.campus.campusmate.models.Event
-- ============================================================
create table if not exists public.events (
    id                  uuid primary key default gen_random_uuid(),
    title               text not null,
    what                text,
    who                 text,
    when_info           text,
    where_info          text,
    why                 text,
    registration_link   text,
    image_url           text,
    author_id           uuid not null references public.users(uid) on delete cascade,
    author_name         text,
    author_role         text,
    department          text references public.departments(name),
    visibility          text not null default 'general' check (visibility in ('general','department')),
    status              text not null default 'pending' check (status in ('pending','approved','rejected','archived')),
    category            text,
    rejection_reason    text,
    approved_by         text,
    start_date          bigint,
    end_date            bigint,
    -- Set by prevent_status_change_by_non_admin() when the post is archived (deleted in the app).
    archived_from_status text,
    archived_at       bigint,
    archived_by       text,
    restored_at       bigint,
    created_at          bigint not null,
    updated_at          bigint,
    approved_at         bigint
);

create index if not exists idx_events_status on public.events(status);
create index if not exists idx_events_visibility on public.events(visibility);
create index if not exists idx_events_department on public.events(department);
create index if not exists idx_events_author on public.events(author_id);
create index if not exists idx_events_author_role on public.events(author_role);
create index if not exists idx_events_created_at on public.events(created_at);
create index if not exists idx_events_archived_at on public.events(archived_at) where status = 'archived';
create index if not exists idx_events_start_date on public.events(start_date);

-- ============================================================
-- organizations
-- Mirrors com.campus.campusmate.models.Organization
-- ============================================================
create table if not exists public.organizations (
    id            uuid primary key default gen_random_uuid(),
    name          text not null,
    description   text,
    leader_id     uuid references public.users(uid) on delete set null,
    leader_name   text,
    department    text references public.departments(name),
    image_url     text,
    status        text not null default 'pending' check (status in ('pending','approved','rejected')),
    created_at    bigint not null
);

create index if not exists idx_organizations_status on public.organizations(status);

-- ============================================================
-- notifications
-- Mirrors com.campus.campusmate.models.AppNotification
-- ============================================================
create table if not exists public.notifications (
    id            uuid primary key default gen_random_uuid(),
    title         text not null,
    message       text,
    type          text check (type in ('announcement','event','approval','registration')),
    reference_id  text,
    user_id       uuid not null references public.users(uid) on delete cascade,
    is_read       boolean not null default false,
    created_at    bigint not null
);

create index if not exists idx_notifications_user on public.notifications(user_id);
create index if not exists idx_notifications_created_at on public.notifications(created_at);

-- ============================================================
-- audit_logs
-- Mirrors com.campus.campusmate.models.AuditLog
-- ============================================================
create table if not exists public.audit_logs (
    id           uuid primary key default gen_random_uuid(),
    user_id      uuid,
    user_email   text,
    action       text not null check (action in ('create','update','delete','approve','reject','login','logout')),
    target_type  text not null check (target_type in ('announcement','event','user','organization','department')),
    target_id    text,
    details      text,
    timestamp    bigint not null
);

create index if not exists idx_audit_logs_user on public.audit_logs(user_id);
create index if not exists idx_audit_logs_timestamp on public.audit_logs(timestamp);

-- ============================================================
-- Security: Row Level Security, enforced via Supabase Auth (auth.uid())
-- ============================================================

-- Helper functions: security definer + stable so they bypass RLS internally
-- (needed to safely query public.users from inside policies on that same
-- table without recursing into RLS).
create or replace function public.is_admin()
returns boolean
language sql stable security definer set search_path = public
as $$
    select exists (
        select 1 from public.users where uid = auth.uid() and role = 'admin'
    );
$$;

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

create or replace function public.current_department()
returns text
language sql stable security definer set search_path = public
as $$
    select department from public.users where uid = auth.uid();
$$;

-- The Live Display kiosk account (role 'live_display') has no department of its own — it's
-- campus-wide signage, not scoped to one department — so current_department() is null for it
-- and `department = null` is never true in SQL. Without this, a real (non-admin) kiosk
-- account could only ever see General-visibility posts, no matter what the client queries for.
create or replace function public.is_display()
returns boolean
language sql stable security definer set search_path = public
as $$
    select exists (
        select 1 from public.users where uid = auth.uid() and role = 'live_display'
    );
$$;

-- Approved faculty member. Faculty-authored posts (author_role = 'faculty') are readable
-- only by faculty (plus admins and the author) — see announcements_select/events_select.
create or replace function public.is_faculty()
returns boolean
language sql stable security definer set search_path = public
as $$
    select exists (
        select 1 from public.users
        where uid = auth.uid() and role = 'faculty' and status = 'approved'
    );
$$;

-- author_role drives the faculty-only rule, so the database stamps it from the author's
-- real role on insert and never lets an update change it.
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

-- Triggers: block non-admins from changing privileged columns even on rows
-- their UPDATE policy otherwise allows.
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

drop trigger if exists trg_users_prevent_privilege_escalation on public.users;
create trigger trg_users_prevent_privilege_escalation
    before update on public.users
    for each row execute function public.prevent_privilege_escalation();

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
        if auth.uid() is null then
            new.archived_by := 'System'; -- archive_ended_events()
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

drop trigger if exists trg_announcements_prevent_status_change on public.announcements;
create trigger trg_announcements_prevent_status_change
    before update on public.announcements
    for each row execute function public.prevent_status_change_by_non_admin();

drop trigger if exists trg_events_prevent_status_change on public.events;
create trigger trg_events_prevent_status_change
    before update on public.events
    for each row execute function public.prevent_status_change_by_non_admin();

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

alter table public.users enable row level security;
alter table public.announcements enable row level security;
alter table public.events enable row level security;
alter table public.organizations enable row level security;
alter table public.notifications enable row level security;
alter table public.audit_logs enable row level security;
alter table public.departments enable row level security;

-- Drop existing policies if they exist (to avoid errors on re-run)
drop policy if exists "users_select_self_or_admin" on public.users;
drop policy if exists "users_insert_self" on public.users;
drop policy if exists "users_update_self_or_admin" on public.users;

drop policy if exists "announcements_select" on public.announcements;
drop policy if exists "announcements_insert_own" on public.announcements;
drop policy if exists "announcements_update_own_or_admin" on public.announcements;
drop policy if exists "announcements_delete_own_or_admin" on public.announcements;

drop policy if exists "events_select" on public.events;
drop policy if exists "events_insert_own" on public.events;
drop policy if exists "events_update_own_or_admin" on public.events;
drop policy if exists "events_delete_own_or_admin" on public.events;

drop policy if exists "organizations_select" on public.organizations;
drop policy if exists "organizations_admin_insert" on public.organizations;
drop policy if exists "organizations_admin_update" on public.organizations;
drop policy if exists "organizations_admin_delete" on public.organizations;

drop policy if exists "notifications_select_own" on public.notifications;
drop policy if exists "notifications_update_own" on public.notifications;

drop policy if exists "audit_logs_insert_own" on public.audit_logs;
drop policy if exists "audit_logs_select_admin" on public.audit_logs;

drop policy if exists "departments_select" on public.departments;
drop policy if exists "departments_admin_insert" on public.departments;
drop policy if exists "departments_admin_update" on public.departments;
drop policy if exists "departments_admin_delete" on public.departments;

-- users
create policy "users_select_self_or_admin"
    on public.users for select
    to authenticated
    using (auth.uid() = uid or public.is_admin());

-- Self-registration may only create what the Register screen does: a pending student or
-- faculty profile. Every other role is created by admins (Edge Functions).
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

create policy "users_update_self_or_admin"
    on public.users for update
    to authenticated
    using (auth.uid() = uid or public.is_admin())
    with check (auth.uid() = uid or public.is_admin());

-- announcements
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

create policy "announcements_insert_own"
    on public.announcements for insert
    to authenticated
    with check (author_id = auth.uid() and public.can_post());

create policy "announcements_update_own_or_admin"
    on public.announcements for update
    to authenticated
    using (public.is_admin() or author_id = auth.uid())
    with check (public.is_admin() or author_id = auth.uid());

create policy "announcements_delete_own_or_admin"
    on public.announcements for delete
    to authenticated
    using (public.is_admin() or author_id = auth.uid());

-- events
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

create policy "events_insert_own"
    on public.events for insert
    to authenticated
    with check (author_id = auth.uid() and public.can_post());

create policy "events_update_own_or_admin"
    on public.events for update
    to authenticated
    using (public.is_admin() or author_id = auth.uid())
    with check (public.is_admin() or author_id = auth.uid());

create policy "events_delete_own_or_admin"
    on public.events for delete
    to authenticated
    using (public.is_admin() or author_id = auth.uid());

-- organizations (CRUD is admin-only; leader_id is just a field admins set)
create policy "organizations_select"
    on public.organizations for select
    to authenticated
    using (public.is_admin() or status = 'approved');

create policy "organizations_admin_insert"
    on public.organizations for insert
    to authenticated
    with check (public.is_admin());

create policy "organizations_admin_update"
    on public.organizations for update
    to authenticated
    using (public.is_admin())
    with check (public.is_admin());

create policy "organizations_admin_delete"
    on public.organizations for delete
    to authenticated
    using (public.is_admin());

-- departments (readable by everyone, incl. pre-login registration; writes are admin-only)
create policy "departments_select"
    on public.departments for select
    to anon, authenticated
    using (true);

create policy "departments_admin_insert"
    on public.departments for insert
    to authenticated
    with check (public.is_admin());

create policy "departments_admin_update"
    on public.departments for update
    to authenticated
    using (public.is_admin())
    with check (public.is_admin());

create policy "departments_admin_delete"
    on public.departments for delete
    to authenticated
    using (public.is_admin());

-- notifications (own row only)
create policy "notifications_select_own"
    on public.notifications for select
    to authenticated
    using (user_id = auth.uid() or public.is_admin());

create policy "notifications_update_own"
    on public.notifications for update
    to authenticated
    using (user_id = auth.uid() or public.is_admin())
    with check (user_id = auth.uid() or public.is_admin());

-- audit_logs (every logAudit() call site logs the acting user, never a target)
create policy "audit_logs_insert_own"
    on public.audit_logs for insert
    to authenticated
    with check (user_id = auth.uid());

create policy "audit_logs_select_admin"
    on public.audit_logs for select
    to authenticated
    using (public.is_admin());

-- ============================================================
-- Storage: "campusmate" bucket for post/profile/organization images
-- ============================================================
insert into storage.buckets (id, name, public)
values ('campusmate', 'campusmate', true)
on conflict (id) do update set public = true;

-- Drop existing storage policies if they exist
drop policy if exists "campusmate_public_read" on storage.objects;
drop policy if exists "campusmate_authenticated_upload" on storage.objects;
drop policy if exists "campusmate_authenticated_update" on storage.objects;
drop policy if exists "campusmate_authenticated_delete" on storage.objects;

create policy "campusmate_public_read"
    on storage.objects for select
    using (bucket_id = 'campusmate');

-- Writes anywhere in the bucket need a signed-in user; the departments/ folder (department
-- logos) is admin-only, matching the admin-only write policies on public.departments.
-- profiles/<uid>/ is writable only by that user (or an admin); see
-- restrict_profile_photo_storage.sql.
create policy "campusmate_authenticated_upload"
    on storage.objects for insert
    to authenticated
    with check (bucket_id = 'campusmate'
                and (name not like 'departments/%' or public.is_admin())
                and (name not like 'profiles/%'
                     or (storage.foldername(name))[2] = auth.uid()::text
                     or public.is_admin()));

create policy "campusmate_authenticated_update"
    on storage.objects for update
    to authenticated
    using (bucket_id = 'campusmate'
           and (name not like 'departments/%' or public.is_admin())
           and (name not like 'profiles/%'
                or (storage.foldername(name))[2] = auth.uid()::text
                or public.is_admin()))
    with check (bucket_id = 'campusmate'
                and (name not like 'departments/%' or public.is_admin())
                and (name not like 'profiles/%'
                     or (storage.foldername(name))[2] = auth.uid()::text
                     or public.is_admin()));

create policy "campusmate_authenticated_delete"
    on storage.objects for delete
    to authenticated
    using (bucket_id = 'campusmate'
           and (name not like 'departments/%' or public.is_admin())
           and (name not like 'profiles/%'
                or (storage.foldername(name))[2] = auth.uid()::text
                or name = 'profiles/profile_' || auth.uid()::text || '.jpg'
                or public.is_admin()));

-- ============================================================
-- Storage: private "student-ids" bucket (see migrations/20261225000001_add_student_id_upload.sql)
-- ============================================================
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

-- ============================================================
-- post_views: view counts for announcements and events (see migrations/20261218000002_add_post_views.sql).
-- Counts are read through the view_count computed column (select=*,view_count), not stored
-- on the post rows, so recording a view never fires the author's realtime notifications.
-- ============================================================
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

-- ============================================================
-- user_activity: admin activity log of logins, logouts and post views
-- (see migrations/20261218000004_add_user_activity.sql). Replaces record_post_view above with the version that
-- also logs the view and doesn't count admins as viewers.
-- ============================================================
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

-- record_post_view (from migrations/20261218000002_add_post_views.sql), now also writing the activity log and no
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

-- ============================================================
-- Realtime: tables the app listens to for live screens (see migrations/20261218000005_enable_realtime.sql)
-- ============================================================
do $$
declare
    t text;
begin
    if not exists (select 1 from pg_publication where pubname = 'supabase_realtime') then
        create publication supabase_realtime;
    end if;
    foreach t in array array['announcements', 'events', 'users', 'user_activity', 'post_views'] loop
        if not exists (
            select 1 from pg_publication_tables
            where pubname = 'supabase_realtime' and schemaname = 'public' and tablename = t
        ) then
            execute format('alter publication supabase_realtime add table public.%I', t);
        end if;
    end loop;
end
$$;

-- ============================================================
-- Ended events move to the archives (see migrations/20261229000003_archive_ended_events.sql)
-- ============================================================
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
