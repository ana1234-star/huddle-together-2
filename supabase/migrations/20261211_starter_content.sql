-- Starter Huddles and editorial conversation prompts.
-- Safe to run more than once. Existing rows are left alone, so later edits stay.
-- This does not create student accounts, messages, likes, or member counts.
--
-- Manage prompts later in the SQL editor:
--   update public.starter_prompts
--     set body = 'New question' where id = 'music-semester-song';
--   update public.starter_prompts set active = false where id = 'music-semester-song';
--   delete from public.starter_prompts where id = 'music-semester-song';
-- Setting active to false hides a prompt and keeps any real replies.
-- Deleting a prompt also deletes its replies.
--
-- Remove a starter Huddle only when that community should leave the app:
--   delete from public.huddles where id = 'gaming';

insert into public.huddles (id, name, description, icon, interests, goals, capacity)
values
  ('gaming', 'Gaming', 'Find people for co-op, recommendations, and low-key game nights.', 'gamecontroller', array['Gaming'], array['Make new friends', 'Find hobby partners'], 15),
  ('food', 'Food', 'Share reliable meals, recipes, and places worth the walk.', 'fork.knife', array['Food'], array['Make new friends', 'Find hobby partners'], 15),
  ('books', 'Books', 'Talk about what you are reading and what to start next.', 'book', array['Books'], array['Meet similar people', 'Find hobby partners'], 15),
  ('outdoors', 'Outdoors', 'Walks, parks, and time outside between classes.', 'leaf', array['Outdoors'], array['Make new friends', 'Find hobby partners'], 15),
  ('travel', 'Travel', 'Weekend ideas, hometowns, and places you want to see.', 'airplane', array['Travel'], array['Make new friends', 'Meet similar people'], 15),
  ('film', 'Film & TV', 'Shows, films, and what is worth watching together.', 'tv', array['Film & TV'], array['Make new friends', 'Meet similar people'], 15)
on conflict (id) do nothing;

create table if not exists public.starter_prompts (
  id text primary key,
  title text not null,
  body text not null,
  category text not null,
  hashtag text not null default '',
  active boolean not null default true,
  sort_order integer not null default 0,
  created_at timestamptz not null default now()
);

create table if not exists public.starter_responses (
  id uuid primary key default gen_random_uuid(),
  prompt_id text not null references public.starter_prompts (id) on delete cascade,
  author_id uuid not null references public.profiles (id) on delete cascade,
  author_name text not null default '',
  body text not null check (char_length(body) between 1 and 1000),
  created_at timestamptz not null default now()
);

create or replace function public.set_starter_response_author()
returns trigger
language plpgsql
security definer
set search_path = public
as $$
begin
  if auth.uid() is null then
    raise exception 'Sign in before continuing.';
  end if;
  new.author_id := auth.uid();
  select coalesce(nullif(username, ''), 'Student')
    into new.author_name
  from public.profiles
  where id = auth.uid();
  if new.author_name is null then
    new.author_name := 'Student';
  end if;
  return new;
end;
$$;

drop trigger if exists starter_responses_set_author on public.starter_responses;
create trigger starter_responses_set_author
  before insert on public.starter_responses
  for each row execute function public.set_starter_response_author();

alter table public.starter_prompts enable row level security;
alter table public.starter_responses enable row level security;

drop policy if exists starter_prompts_select on public.starter_prompts;
create policy starter_prompts_select on public.starter_prompts
for select to authenticated
using (
  active
  or exists (
    select 1 from public.profiles
    where id = auth.uid() and role = 'moderator'
  )
);

drop policy if exists starter_prompts_update on public.starter_prompts;
create policy starter_prompts_update on public.starter_prompts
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

drop policy if exists starter_responses_select on public.starter_responses;
create policy starter_responses_select on public.starter_responses
for select to authenticated
using (true);

drop policy if exists starter_responses_insert on public.starter_responses;
create policy starter_responses_insert on public.starter_responses
for insert to authenticated
with check (author_id = auth.uid());

drop policy if exists starter_responses_delete on public.starter_responses;
create policy starter_responses_delete on public.starter_responses
for delete to authenticated
using (author_id = auth.uid());

grant select, update on public.starter_prompts to authenticated;
grant select, insert, delete on public.starter_responses to authenticated;

insert into public.starter_prompts (id, title, body, category, hashtag, sort_order)
values
  ('campus-small-thing', 'A small campus moment', 'What is one small thing that made campus feel a little more like yours?', 'Campus life', '#campuslife', 10),
  ('campus-quiet-hour', 'A quiet hour', 'Where do you go when you want a quiet hour between classes?', 'Campus life', '#campuslife', 20),
  ('college-first-week', 'First-week advice', 'What is something you wish you had known during your first week?', 'College experiences', '#college', 30),
  ('college-surprise', 'A surprise', 'What class, club, or moment surprised you after you arrived?', 'College experiences', '#college', 40),
  ('music-semester-song', 'This semester''s song', 'What song feels like this semester for you?', 'Music', '#music', 50),
  ('music-walking', 'Walking music', 'What do you play when you are walking across campus?', 'Music', '#music', 60),
  ('sports-playing-watching', 'Playing or watching', 'Are you playing, watching, or both this season?', 'Sports', '#sports', 70),
  ('sports-weeknight', 'Worth staying out', 'What game would you show up for, even on a weeknight?', 'Sports', '#sports', 80),
  ('food-reliable-meal', 'The reliable meal', 'What campus meal can you count on when the day runs long?', 'Food', '#food', 90),
  ('food-craving', 'This week''s craving', 'What are you cooking, picking up, or craving this week?', 'Food', '#food', 100),
  ('hobby-try-together', 'Try it together', 'What have you been wanting to try if someone else was up for it?', 'Hobbies', '#hobbies', 110),
  ('hobby-learning', 'Learning out loud', 'What hobby would you pick up if someone else was learning too?', 'Hobbies', '#hobbies', 120)
on conflict (id) do nothing;
