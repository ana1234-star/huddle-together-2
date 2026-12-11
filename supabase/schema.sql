-- Run this whole script in the Supabase SQL editor.
-- Then deploy supabase/functions/notify-message and add these function secrets:
--   WEBHOOK_SECRET, APNS_KEY_ID, APNS_TEAM_ID, APNS_PRIVATE_KEY, APNS_BUNDLE_ID
-- Optional: APNS_HOST (defaults to the Apple sandbox).
-- Database webhook: INSERT on public.messages, header x-huddle-webhook-secret.
-- Auth → Email: turn off "Confirm email" so a new account can sign in immediately.
-- Make a moderator with:
--   update public.profiles set role = 'moderator' where id = '<user uuid>';
-- Deploy supabase/functions/delete-account. It uses the service role already
-- available to Edge Functions. That function deletes the person's messages
-- before removing the auth user.

create table if not exists public.profiles (
  id uuid primary key references auth.users (id) on delete cascade,
  username text not null default '',
  bio text not null default '',
  avatar integer,
  interests text[] not null default '{}',
  goals text[] not null default '{}',
  profile_visibility text not null default 'Joined Huddles',
  messages_from text not null default 'Group conversations only',
  message_updates boolean not null default true,
  quiet_hours boolean not null default false,
  quiet_start integer not null default 22,
  quiet_end integer not null default 8,
  role text not null default 'member' check (role in ('member', 'moderator')),
  completed_onboarding boolean not null default false
);

create table if not exists public.huddles (
  id text primary key,
  name text not null,
  description text not null,
  icon text not null,
  interests text[] not null,
  goals text[] not null,
  capacity integer not null check (capacity between 3 and 15)
);

create table if not exists public.memberships (
  user_id uuid not null references public.profiles (id) on delete cascade,
  huddle_id text not null references public.huddles (id),
  status text not null default 'joined' check (status in ('joined', 'left')),
  points integer not null default 0,
  growth jsonb not null default '{}'::jsonb,
  primary key (user_id, huddle_id)
);

create table if not exists public.messages (
  id uuid primary key,
  huddle_id text not null references public.huddles (id),
  author_id uuid references public.profiles (id) on delete set null,
  author_name text not null,
  text text not null check (char_length(text) between 1 and 2000),
  reply_to uuid references public.messages (id),
  created_at timestamptz not null default now()
);

create table if not exists public.blocks (
  blocker_id uuid not null references public.profiles (id) on delete cascade,
  blocked_id uuid not null references public.profiles (id) on delete cascade,
  blocked_name text not null default '',
  created_at timestamptz not null default now(),
  primary key (blocker_id, blocked_id),
  check (blocker_id <> blocked_id)
);

create table if not exists public.reports (
  id uuid primary key default gen_random_uuid(),
  reporter_id uuid not null references public.profiles (id) on delete cascade,
  subject text not null,
  reason text not null check (char_length(reason) between 1 and 2000),
  status text not null default 'open' check (status in ('open', 'resolved')),
  created_at timestamptz not null default now()
);

create table if not exists public.device_tokens (
  token text primary key,
  user_id uuid not null references public.profiles (id) on delete cascade,
  timezone_offset_minutes integer not null default 0,
  updated_at timestamptz not null default now()
);

insert into public.huddles (id, name, description, icon, interests, goals, capacity)
values
  ('sports', 'Sports', 'Celebrate small wins, favorite teams, and the joy of playing.', 'basketball', array['Sports'], array['Make new friends', 'Find hobby partners'], 15),
  ('music', 'Music', 'Swap songs, discover sounds, and find your rhythm together.', 'headphones', array['Music'], array['Make new friends', 'Meet similar people'], 15),
  ('arts', 'Arts', 'Share little creations and big ideas. Every kind of creativity belongs.', 'paintpalette', array['Arts'], array['Find hobby partners', 'Meet similar people'], 15),
  ('dance', 'Dance', 'Explore movement, favorite styles, and the stories behind them.', 'figure.dance', array['Dance'], array['Make new friends', 'Find hobby partners'], 15),
  ('exploring', 'Just Exploring', 'Follow your curiosity. Discover something new with a friendly circle.', 'sparkles', array['Just Exploring'], array['Make new friends', 'Meet similar people'], 15),
  ('gaming', 'Gaming', 'Find people for co-op, recommendations, and low-key game nights.', 'gamecontroller', array['Gaming'], array['Make new friends', 'Find hobby partners'], 15),
  ('food', 'Food', 'Share reliable meals, recipes, and places worth the walk.', 'fork.knife', array['Food'], array['Make new friends', 'Find hobby partners'], 15),
  ('books', 'Books', 'Talk about what you are reading and what to start next.', 'book', array['Books'], array['Meet similar people', 'Find hobby partners'], 15),
  ('outdoors', 'Outdoors', 'Walks, parks, and time outside between classes.', 'leaf', array['Outdoors'], array['Make new friends', 'Find hobby partners'], 15),
  ('travel', 'Travel', 'Weekend ideas, hometowns, and places you want to see.', 'airplane', array['Travel'], array['Make new friends', 'Meet similar people'], 15),
  ('film', 'Film & TV', 'Shows, films, and what is worth watching together.', 'tv', array['Film & TV'], array['Make new friends', 'Meet similar people'], 15)
on conflict (id) do nothing;

alter table public.messages replica identity full;

create or replace function public.handle_new_user()
returns trigger
language plpgsql
security definer
set search_path = public
as $$
begin
  insert into public.profiles (id) values (new.id) on conflict (id) do nothing;
  return new;
end;
$$;

drop trigger if exists on_auth_user_created on auth.users;
create trigger on_auth_user_created
  after insert on auth.users
  for each row execute function public.handle_new_user();

create or replace function public.keep_profile_role()
returns trigger
language plpgsql
security definer
set search_path = public
as $$
begin
  if auth.uid() is null then
    return new;
  end if;
  if tg_op = 'INSERT' then
    new.role := 'member';
    return new;
  end if;
  if new.role is distinct from old.role and not exists (
    select 1 from public.profiles where id = auth.uid() and role = 'moderator'
  ) then
    new.role := old.role;
  end if;
  return new;
end;
$$;

drop trigger if exists profiles_keep_role on public.profiles;
create trigger profiles_keep_role
  before insert or update on public.profiles
  for each row execute function public.keep_profile_role();

create or replace function public.huddle_member_counts()
returns table (huddle_id text, member_count integer)
language sql
security definer
set search_path = public
as $$
  select memberships.huddle_id, count(*)::integer
  from public.memberships
  where memberships.status = 'joined'
  group by memberships.huddle_id;
$$;

create or replace function public.join_huddle(target text)
returns void
language plpgsql
security definer
set search_path = public
as $$
declare
  cap integer;
  existing text;
  current_count integer;
begin
  if auth.uid() is null then
    raise exception 'Sign in before continuing.';
  end if;
  perform pg_advisory_xact_lock(hashtext(target));
  select capacity into cap from public.huddles where id = target;
  if cap is null then
    raise exception 'Unknown huddle';
  end if;
  select status into existing
  from public.memberships
  where user_id = auth.uid() and huddle_id = target;
  if existing = 'joined' then
    return;
  end if;
  select count(*) into current_count
  from public.memberships
  where huddle_id = target and status = 'joined';
  if current_count >= cap then
    raise exception 'This huddle is full';
  end if;
  insert into public.memberships (user_id, huddle_id, status)
  values (auth.uid(), target, 'joined')
  on conflict (user_id, huddle_id) do update set status = 'joined';
end;
$$;

create or replace function public.leave_huddle(target text)
returns void
language plpgsql
security definer
set search_path = public
as $$
begin
  update public.memberships
  set status = 'left'
  where user_id = auth.uid() and huddle_id = target;
end;
$$;

create or replace function public.register_device(device_token text, offset_minutes integer)
returns void
language plpgsql
security definer
set search_path = public
as $$
begin
  if auth.uid() is null then
    raise exception 'Sign in before continuing.';
  end if;
  insert into public.device_tokens (token, user_id, timezone_offset_minutes)
  values (device_token, auth.uid(), offset_minutes)
  on conflict (token) do update
  set user_id = excluded.user_id,
      timezone_offset_minutes = excluded.timezone_offset_minutes,
      updated_at = now();
end;
$$;

alter table public.profiles enable row level security;
alter table public.huddles enable row level security;
alter table public.memberships enable row level security;
alter table public.messages enable row level security;
alter table public.blocks enable row level security;
alter table public.reports enable row level security;
alter table public.device_tokens enable row level security;

drop policy if exists profiles_select on public.profiles;
create policy profiles_select on public.profiles
for select to authenticated
using (
  id = auth.uid()
  or (
    profile_visibility = 'Joined Huddles'
    and exists (
      select 1
      from public.memberships mine
      join public.memberships theirs
        on theirs.huddle_id = mine.huddle_id
      where mine.user_id = auth.uid()
        and theirs.user_id = profiles.id
        and mine.status = 'joined'
        and theirs.status = 'joined'
    )
  )
);

drop policy if exists profiles_insert on public.profiles;
create policy profiles_insert on public.profiles
for insert to authenticated
with check (id = auth.uid());

drop policy if exists profiles_update on public.profiles;
create policy profiles_update on public.profiles
for update to authenticated
using (id = auth.uid())
with check (id = auth.uid());

drop policy if exists huddles_select on public.huddles;
create policy huddles_select on public.huddles
for select to authenticated
using (true);

-- Reads membership without applying RLS. A policy that queried memberships directly
-- would run this same policy again and Postgres would report infinite recursion.
create or replace function public.is_joined_member(target_huddle text)
returns boolean
language sql
stable
security definer
set search_path = public
as $$
  select exists (
    select 1
    from public.memberships
    where user_id = auth.uid()
      and huddle_id = target_huddle
      and status = 'joined'
  );
$$;

revoke all on function public.is_joined_member(text) from public;
grant execute on function public.is_joined_member(text) to authenticated;

drop policy if exists memberships_select on public.memberships;
create policy memberships_select on public.memberships
for select to authenticated
using (
  user_id = auth.uid()
  or public.is_joined_member(huddle_id)
);

drop policy if exists memberships_update on public.memberships;
create policy memberships_update on public.memberships
for update to authenticated
using (user_id = auth.uid())
with check (user_id = auth.uid());

drop policy if exists messages_select on public.messages;
create policy messages_select on public.messages
for select to authenticated
using (
  exists (
    select 1 from public.memberships mine
    where mine.user_id = auth.uid()
      and mine.huddle_id = messages.huddle_id
      and mine.status = 'joined'
  )
);

drop policy if exists messages_insert on public.messages;
create policy messages_insert on public.messages
for insert to authenticated
with check (
  author_id = auth.uid()
  and exists (
    select 1 from public.memberships mine
    where mine.user_id = auth.uid()
      and mine.huddle_id = messages.huddle_id
      and mine.status = 'joined'
  )
  and not exists (
    select 1
    from public.blocks
    join public.memberships member
      on member.user_id = blocks.blocker_id
     and member.huddle_id = messages.huddle_id
     and member.status = 'joined'
    where blocks.blocked_id = auth.uid()
  )
  and exists (
    select 1 from public.profiles
    where id = auth.uid()
      and messages_from <> 'Nobody'
  )
);

drop policy if exists blocks_select on public.blocks;
create policy blocks_select on public.blocks
for select to authenticated
using (blocker_id = auth.uid());

drop policy if exists blocks_insert on public.blocks;
create policy blocks_insert on public.blocks
for insert to authenticated
with check (blocker_id = auth.uid());

drop policy if exists blocks_delete on public.blocks;
create policy blocks_delete on public.blocks
for delete to authenticated
using (blocker_id = auth.uid());

drop policy if exists reports_select on public.reports;
create policy reports_select on public.reports
for select to authenticated
using (
  reporter_id = auth.uid()
  or exists (
    select 1 from public.profiles
    where id = auth.uid() and role = 'moderator'
  )
);

drop policy if exists reports_insert on public.reports;
create policy reports_insert on public.reports
for insert to authenticated
with check (reporter_id = auth.uid());

drop policy if exists reports_update on public.reports;
create policy reports_update on public.reports
for update to authenticated
using (
  exists (
    select 1 from public.profiles
    where id = auth.uid() and role = 'moderator'
  )
)
with check (
  exists (
    select 1 from public.profiles
    where id = auth.uid() and role = 'moderator'
  )
);

revoke all on public.device_tokens from anon, authenticated;
grant select, insert, update on public.profiles to authenticated;
grant select on public.huddles to authenticated;
grant select, update on public.memberships to authenticated;
grant select, insert on public.messages to authenticated;
grant select, insert, delete on public.blocks to authenticated;
grant select, insert, update on public.reports to authenticated;

revoke all on function public.join_huddle(text) from public;
revoke all on function public.leave_huddle(text) from public;
revoke all on function public.register_device(text, integer) from public;
revoke all on function public.huddle_member_counts() from public;
grant execute on function public.join_huddle(text) to authenticated;
grant execute on function public.leave_huddle(text) to authenticated;
grant execute on function public.register_device(text, integer) to authenticated;
grant execute on function public.huddle_member_counts() to authenticated;

do $$
begin
  alter publication supabase_realtime add table public.messages;
exception
  when duplicate_object then null;
end $$;

-- Editorial prompts and extra Huddles are created in
-- supabase/migrations/20261211_starter_content.sql.
-- Run that file on an existing project. A brand-new database should run it
-- after this script so the starter rows and policies exist.
