-- Migration: live updates (Supabase Realtime) for the app's screens.
--
-- Adds the tables the app listens to while it's open to the supabase_realtime
-- publication. Realtime applies each table's RLS to every subscriber, so people only
-- receive changes to rows they could already read: posts they can see, their own users
-- row (admins: all), and the activity log / post_views for admins only.
--
-- Run this ONCE in the Supabase SQL Editor (or via `supabase db push`). Safe to re-run.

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
