-- supabase_full_setup.sql — Novus Ops Hub
-- Builds EVERY table, the login roles, the access rules, the image bucket and
-- the live-update settings the app uses, in a brand-new Supabase project.
-- Run once: SQL Editor > New query > paste all of this > Run.
-- Safe to run again: it skips anything that already exists.

-- ═════════════════════════════════════════════════════════════════════════
-- 1. TABLES
-- ═════════════════════════════════════════════════════════════════════════

-- DDS Announcements (dds-announcements.html)
create table if not exists public.announcements (
  id          text primary key,
  plant_id    text,
  number      text,
  text        text not null default '',
  date        text not null default '',
  image       text not null default '',
  color       text not null default '',
  created_at  timestamptz not null default now()
);

-- Rules of Engagement (··· menu)
create table if not exists public.rules (
  id          text primary key,
  text        text not null default '',
  date        text not null default '',
  created_at  timestamptz not null default now()
);

-- Needs Action (··· menu and needs-action.html)
create table if not exists public.needs_action (
  id              text primary key,
  date            text not null default '',
  description     text not null default '',
  owner           text not null default '',
  completed_date  text not null default '',
  created_at      timestamptz not null default now()
);

-- Play Call (play-call.html)
create table if not exists public.play_call (
  id          text primary key,
  plant_id    text,
  owner       text not null default '',
  text        text not null default '',
  webhook     text not null default '',
  date        text not null default '',
  created_at  timestamptz not null default now()
);

-- Weekly Staff Meeting: one row per department (weekly-staff-meeting.html)
create table if not exists public.weekly_staff_meeting (
  dept         text primary key,
  lw_items     jsonb not null default '[]'::jsonb,
  tw_items     jsonb not null default '[]'::jsonb,
  front_tiles  jsonb not null default '[]'::jsonb,
  back_tiles   jsonb not null default '[]'::jsonb,
  updated_at   timestamptz not null default now()
);

-- Lean initiatives (weekly-staff-meeting.html)
create table if not exists public.lean_initiatives (
  id                       text primary key,
  dept                     text not null default '',
  title                    text not null default '',
  owner                    text not null default '',
  category                 text not null default 'Process',
  status                   text not null default 'Proposed',
  est_hours_saved          numeric not null default 0,
  actual_hours_saved       numeric not null default 0,
  est_material_savings     numeric not null default 0,
  actual_material_savings  numeric not null default 0,
  notes                    text not null default '',
  week_flagged             text not null default '',
  completed_date           text not null default '',
  created_at               timestamptz not null default now()
);

-- Lean "current state" text per department (weekly-staff-meeting.html)
create table if not exists public.lean_dept_state (
  dept           text primary key,
  current_state  text not null default '',
  updated_at     timestamptz not null default now()
);

-- DDS Highlights: one row per department (dds-dashboard.html)
create table if not exists public.dds_highlights (
  dept        text primary key,
  employee    text not null default '',
  note        text not null default '',
  updated_by  text not null default '',
  updated_at  timestamptz not null default now()
);

-- Custom dashboard widgets (dds-dashboard.html, ··· > Manage Custom Widgets)
create table if not exists public.dashboard_custom_widgets (
  id           text primary key,
  plant_id     text not null,
  panel_id     text not null,
  sheet        text not null,
  field        text not null,
  widget_type  text not null,
  agg          text,
  range_days   integer not null default 30,
  target       numeric,
  target_dir   text not null default 'gte',
  full_width   boolean not null default false,
  label        text not null default '',
  created_by   text not null default '',
  created_at   timestamptz not null default now()
);

-- Start-up action items per line (dds-dashboard.html)
create table if not exists public.startup_actions (
  id            text primary key,
  plant_id      text not null,
  line          text not null,
  text          text not null default '',
  owner         text not null default '',
  created_by    text not null default '',
  created_at    timestamptz not null default now(),
  completed_at  timestamptz,
  completed_by  text not null default ''
);

-- Weekly KPIs: one row per plant, written by the uploader (weekly-kpis.html)
create table if not exists public.weekly_kpi_data (
  plant_id     text primary key,
  data         jsonb       not null,
  latest_week  date        not null,
  generated    date,
  source       text,
  updated_at   timestamptz not null default now()
);

-- Admin settings: one row per plant (settings.html)
create table if not exists public.app_settings (
  plant_id    text primary key,
  settings    jsonb       not null default '{}'::jsonb,
  updated_by  text        not null default '',
  updated_at  timestamptz not null default now()
);


-- Daily department numbers typed into the app (data-entry.html).
-- One row per date + department (+ line or city where a department has several).
-- `data` holds the fields, named exactly like the Excel columns.
create table if not exists public.daily_entries (
  id          text primary key,              -- 'YYYY-MM-DD|Sheet|Part'
  entry_date  date not null,
  sheet       text not null,                 -- 'QA', 'Production', 'Warehouse', ...
  part        text not null default '',      -- line (Production) or city (Warehouse, Inventory Control)
  data        jsonb not null default '{}'::jsonb,
  entered_by  text not null default '',
  updated_at  timestamptz not null default now()
);
create index if not exists daily_entries_date on public.daily_entries (entry_date);

-- Every change to daily_entries, written automatically (audit trail).
create table if not exists public.daily_entries_log (
  log_id      bigserial primary key,
  entry_id    text not null,
  entry_date  date not null,
  sheet       text not null,
  part        text not null default '',
  old_data    jsonb,
  new_data    jsonb,
  changed_by  text not null default '',
  changed_at  timestamptz not null default now()
);
create index if not exists daily_entries_log_sheet on public.daily_entries_log (sheet, changed_at desc);

create or replace function public.log_daily_entry() returns trigger
language plpgsql security definer set search_path = public as $$
begin
  if tg_op = 'DELETE' then
    insert into daily_entries_log (entry_id, entry_date, sheet, part, old_data, new_data, changed_by)
    values (old.id, old.entry_date, old.sheet, old.part, old.data, null, old.entered_by);
    return old;
  end if;
  if tg_op = 'UPDATE' and new.data is not distinct from old.data then
    return new;   -- nothing changed
  end if;
  insert into daily_entries_log (entry_id, entry_date, sheet, part, old_data, new_data, changed_by)
  values (new.id, new.entry_date, new.sheet, new.part,
          case when tg_op = 'UPDATE' then old.data end, new.data, new.entered_by);
  return new;
end $$;

drop trigger if exists daily_entries_audit on public.daily_entries;
create trigger daily_entries_audit after insert or update or delete on public.daily_entries
  for each row execute function public.log_daily_entry();


-- L2L numbers, written by the GitHub Action every 3 hours (replaces the
-- public l2l-data.json file). One row per date + line; line '' holds the
-- day's Code Red / Code Yellow counts.
create table if not exists public.l2l_data (
  id           text primary key,             -- 'YYYY-MM-DD|LINE'
  entry_date   date not null,
  line         text not null default '',
  oee          numeric,
  downtime     numeric,                       -- minutes, unplanned
  code_red     integer,
  code_yellow  integer,
  synced_at    timestamptz not null default now()
);
create index if not exists l2l_data_date on public.l2l_data (entry_date);

-- One row per login account. Created automatically when you add a user in
-- Supabase > Authentication > Users. role: 'admin' (can change things) or
-- 'viewer' (read only).
create table if not exists public.profiles (
  id          uuid primary key references auth.users (id) on delete cascade,
  email       text not null default '',
  username    text not null default '',
  role        text not null default 'viewer' check (role in ('admin', 'viewer')),
  created_at  timestamptz not null default now()
);

-- New login → new profile. The very first account becomes an admin;
-- everyone after starts as a viewer until an admin changes them in Settings.
create or replace function public.handle_new_user() returns trigger
language plpgsql security definer set search_path = public as $$
begin
  insert into profiles (id, email, username, role)
  values (new.id, coalesce(new.email, ''), split_part(coalesce(new.email, ''), '@', 1),
          case when exists (select 1 from profiles) then 'viewer' else 'admin' end)
  on conflict (id) do nothing;
  return new;
end $$;
drop trigger if exists on_auth_user_created on auth.users;
create trigger on_auth_user_created after insert on auth.users
  for each row execute function public.handle_new_user();

-- Accounts that already existed before this script ran get a profile too.
insert into public.profiles (id, email, username, role)
select u.id, coalesce(u.email, ''), split_part(coalesce(u.email, ''), '@', 1), 'viewer'
from auth.users u
on conflict (id) do nothing;
update public.profiles set role = 'admin'
where id = (select id from public.profiles order by created_at limit 1)
  and not exists (select 1 from public.profiles where role = 'admin');

-- Is the signed-in person an admin? / What's their username?
create or replace function public.is_admin() returns boolean
language sql stable security definer set search_path = public as $$
  select exists (select 1 from profiles where id = auth.uid() and role = 'admin');
$$;
create or replace function public.current_username() returns text
language sql stable security definer set search_path = public as $$
  select coalesce((select username from profiles where id = auth.uid()), '');
$$;

-- "Entered by" / "updated by" are filled in by the database from the login,
-- so nobody can save under someone else's name.
create or replace function public.stamp_entered_by() returns trigger
language plpgsql security definer set search_path = public as $$
begin
  if auth.uid() is not null then new.entered_by := current_username(); end if;
  return new;
end $$;
drop trigger if exists daily_entries_stamp on public.daily_entries;
create trigger daily_entries_stamp before insert or update on public.daily_entries
  for each row execute function public.stamp_entered_by();

create or replace function public.stamp_updated_by() returns trigger
language plpgsql security definer set search_path = public as $$
begin
  if auth.uid() is not null then new.updated_by := current_username(); end if;
  return new;
end $$;
drop trigger if exists app_settings_stamp on public.app_settings;
create trigger app_settings_stamp before insert or update on public.app_settings
  for each row execute function public.stamp_updated_by();
drop trigger if exists dds_highlights_stamp on public.dds_highlights;
create trigger dds_highlights_stamp before insert or update on public.dds_highlights
  for each row execute function public.stamp_updated_by();

-- ═════════════════════════════════════════════════════════════════════════
-- 2. ACCESS RULES (row-level security) — enforced by the database itself
-- ═════════════════════════════════════════════════════════════════════════
-- • Not signed in:  can't read or change anything.
-- • Viewer:         can read everything, change nothing.
-- • Admin:          can read and change everything.
-- • Change log, Weekly KPIs, L2L data: read-only for everyone in the app
--   (written by the database trigger, the KPI uploader, the GitHub Action).

-- Remove the old open access from earlier versions of this script.
do $$
declare t text;
begin
  foreach t in array array[
    'announcements','rules','needs_action','play_call','weekly_staff_meeting',
    'lean_initiatives','lean_dept_state','dds_highlights','dashboard_custom_widgets',
    'startup_actions','app_settings','daily_entries','daily_entries_log',
    'weekly_kpi_data','l2l_data','profiles'
  ] loop
    execute format('alter table public.%I enable row level security', t);
    execute format('drop policy if exists "app read" on public.%I', t);
    execute format('drop policy if exists "app write" on public.%I', t);
    execute format('drop policy if exists "kpi read" on public.%I', t);
    execute format('drop policy if exists "log read" on public.%I', t);
    execute format('drop policy if exists "signed in read" on public.%I', t);
    execute format('drop policy if exists "admin write" on public.%I', t);
    execute format('revoke all on public.%I from anon', t);
  end loop;
end $$;

-- Read: signed-in users. Write: admins.
do $$
declare t text;
begin
  foreach t in array array[
    'announcements','rules','needs_action','play_call','weekly_staff_meeting',
    'lean_initiatives','lean_dept_state','dds_highlights','dashboard_custom_widgets',
    'startup_actions','app_settings','daily_entries'
  ] loop
    execute format('create policy "signed in read" on public.%I for select to authenticated using (true)', t);
    execute format('create policy "admin write" on public.%I for all to authenticated using (public.is_admin()) with check (public.is_admin())', t);
    execute format('grant select, insert, update, delete on public.%I to authenticated', t);
  end loop;

  foreach t in array array['daily_entries_log','weekly_kpi_data','l2l_data'] loop
    execute format('create policy "signed in read" on public.%I for select to authenticated using (true)', t);
    execute format('grant select on public.%I to authenticated', t);
  end loop;
end $$;

-- Profiles: you can see your own; admins see and edit everyone's (role, username).
drop policy if exists "own or admin read" on public.profiles;
create policy "own or admin read" on public.profiles for select to authenticated
  using (id = auth.uid() or public.is_admin());
drop policy if exists "admin edit" on public.profiles;
create policy "admin edit" on public.profiles for update to authenticated
  using (public.is_admin()) with check (public.is_admin());
grant select, update (username, role) on public.profiles to authenticated;

grant usage on schema public to anon, authenticated, service_role;
grant all on all tables in schema public to service_role;
grant usage, select on all sequences in schema public to service_role;
grant execute on function public.is_admin(), public.current_username() to authenticated;

-- ═════════════════════════════════════════════════════════════════════════
-- 3. LIVE UPDATES (other open screens refresh when data changes)
-- ═════════════════════════════════════════════════════════════════════════
do $$
declare t text;
begin
  foreach t in array array[
    'announcements','rules','needs_action','play_call','weekly_staff_meeting',
    'lean_initiatives','lean_dept_state','dds_highlights',
    'dashboard_custom_widgets','startup_actions','weekly_kpi_data','daily_entries','l2l_data'
  ] loop
    if not exists (select 1 from pg_publication_tables
                   where pubname = 'supabase_realtime' and schemaname = 'public' and tablename = t) then
      execute format('alter publication supabase_realtime add table public.%I', t);
    end if;
  end loop;
end $$;

-- ═════════════════════════════════════════════════════════════════════════
-- 4. IMAGE STORAGE (Weekly Staff Meeting photos)
-- ═════════════════════════════════════════════════════════════════════════
insert into storage.buckets (id, name, public)
values ('staff-meeting-images', 'staff-meeting-images', true)
on conflict (id) do nothing;

drop policy if exists "staff images upload" on storage.objects;
create policy "staff images upload" on storage.objects
  for insert to authenticated
  with check (bucket_id = 'staff-meeting-images' and public.is_admin());

-- ═════════════════════════════════════════════════════════════════════════
-- 5. CHECK: lists the 16 tables. Expect 16 rows in the results panel.
-- ═════════════════════════════════════════════════════════════════════════
select table_name
from information_schema.tables
where table_schema = 'public'
  and table_name in ('announcements','rules','needs_action','play_call','weekly_staff_meeting',
                     'lean_initiatives','lean_dept_state','dds_highlights','dashboard_custom_widgets',
                     'startup_actions','weekly_kpi_data','app_settings','daily_entries','daily_entries_log',
                     'l2l_data','profiles')
order by table_name;
