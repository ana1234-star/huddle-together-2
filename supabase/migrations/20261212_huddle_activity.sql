-- Adds huddle message editing, daily prompt responses, and weekly votes.
-- Safe to run more than once. Existing rows are left alone.

drop policy if exists messages_update on public.messages;
create policy messages_update on public.messages
for update to authenticated
using (author_id = auth.uid())
with check (author_id = auth.uid());

drop policy if exists messages_delete on public.messages;
create policy messages_delete on public.messages
for delete to authenticated
using (author_id = auth.uid());

grant update, delete on public.messages to authenticated;

drop policy if exists forum_comments_update on public.forum_comments;
create policy forum_comments_update on public.forum_comments
for update to authenticated
using (author_id = auth.uid())
with check (author_id = auth.uid());

grant update on public.forum_comments to authenticated;

create table if not exists public.huddle_prompt_responses (
  id uuid primary key default gen_random_uuid(),
  huddle_id text not null references public.huddles (id) on delete cascade,
  author_id uuid not null references public.profiles (id) on delete cascade,
  prompt_date date not null,
  prompt_text text not null,
  body text not null check (char_length(body) between 1 and 2000),
  created_at timestamptz not null default now(),
  unique (huddle_id, author_id, prompt_date)
);

create table if not exists public.huddle_response_likes (
  response_id uuid not null references public.huddle_prompt_responses (id) on delete cascade,
  user_id uuid not null references public.profiles (id) on delete cascade,
  primary key (response_id, user_id)
);

create table if not exists public.huddle_response_replies (
  id uuid primary key default gen_random_uuid(),
  response_id uuid not null references public.huddle_prompt_responses (id) on delete cascade,
  author_id uuid not null references public.profiles (id) on delete cascade,
  body text not null check (char_length(body) between 1 and 2000),
  created_at timestamptz not null default now()
);

create table if not exists public.huddle_week_votes (
  week_start date not null,
  voter_id uuid not null references public.profiles (id) on delete cascade,
  huddle_id text not null references public.huddles (id) on delete cascade,
  primary key (week_start, voter_id)
);

alter table public.huddle_prompt_responses enable row level security;
alter table public.huddle_response_likes enable row level security;
alter table public.huddle_response_replies enable row level security;
alter table public.huddle_week_votes enable row level security;

drop policy if exists huddle_prompt_responses_select on public.huddle_prompt_responses;
create policy huddle_prompt_responses_select on public.huddle_prompt_responses
for select to authenticated
using (author_id = auth.uid() or prompt_date < current_date);

drop policy if exists huddle_prompt_responses_insert on public.huddle_prompt_responses;
create policy huddle_prompt_responses_insert on public.huddle_prompt_responses
for insert to authenticated
with check (
  author_id = auth.uid()
  and exists (
    select 1 from public.memberships mine
    where mine.user_id = auth.uid()
      and mine.huddle_id = huddle_prompt_responses.huddle_id
      and mine.status = 'joined'
  )
);

drop policy if exists huddle_prompt_responses_update on public.huddle_prompt_responses;
create policy huddle_prompt_responses_update on public.huddle_prompt_responses
for update to authenticated
using (author_id = auth.uid())
with check (author_id = auth.uid());

drop policy if exists huddle_prompt_responses_delete on public.huddle_prompt_responses;
create policy huddle_prompt_responses_delete on public.huddle_prompt_responses
for delete to authenticated
using (author_id = auth.uid());

drop policy if exists huddle_response_likes_select on public.huddle_response_likes;
create policy huddle_response_likes_select on public.huddle_response_likes
for select to authenticated
using (true);

drop policy if exists huddle_response_likes_insert on public.huddle_response_likes;
create policy huddle_response_likes_insert on public.huddle_response_likes
for insert to authenticated
with check (
  user_id = auth.uid()
  and exists (
    select 1 from public.huddle_prompt_responses response
    where response.id = huddle_response_likes.response_id
      and response.prompt_date < current_date
  )
);

drop policy if exists huddle_response_likes_delete on public.huddle_response_likes;
create policy huddle_response_likes_delete on public.huddle_response_likes
for delete to authenticated
using (user_id = auth.uid());

drop policy if exists huddle_response_replies_select on public.huddle_response_replies;
create policy huddle_response_replies_select on public.huddle_response_replies
for select to authenticated
using (
  exists (
    select 1 from public.huddle_prompt_responses response
    where response.id = huddle_response_replies.response_id
      and response.prompt_date < current_date
  )
);

drop policy if exists huddle_response_replies_insert on public.huddle_response_replies;
create policy huddle_response_replies_insert on public.huddle_response_replies
for insert to authenticated
with check (
  author_id = auth.uid()
  and exists (
    select 1 from public.huddle_prompt_responses response
    where response.id = huddle_response_replies.response_id
      and response.prompt_date < current_date
  )
);

drop policy if exists huddle_response_replies_update on public.huddle_response_replies;
create policy huddle_response_replies_update on public.huddle_response_replies
for update to authenticated
using (author_id = auth.uid())
with check (author_id = auth.uid());

drop policy if exists huddle_response_replies_delete on public.huddle_response_replies;
create policy huddle_response_replies_delete on public.huddle_response_replies
for delete to authenticated
using (author_id = auth.uid());

drop policy if exists huddle_week_votes_select on public.huddle_week_votes;
create policy huddle_week_votes_select on public.huddle_week_votes
for select to authenticated
using (voter_id = auth.uid());

drop policy if exists huddle_week_votes_insert on public.huddle_week_votes;
create policy huddle_week_votes_insert on public.huddle_week_votes
for insert to authenticated
with check (
  voter_id = auth.uid()
  and exists (
    select 1 from public.memberships mine
    where mine.user_id = auth.uid()
      and mine.huddle_id = huddle_week_votes.huddle_id
      and mine.status = 'joined'
  )
);

drop policy if exists huddle_week_votes_update on public.huddle_week_votes;
create policy huddle_week_votes_update on public.huddle_week_votes
for update to authenticated
using (voter_id = auth.uid())
with check (
  voter_id = auth.uid()
  and exists (
    select 1 from public.memberships mine
    where mine.user_id = auth.uid()
      and mine.huddle_id = huddle_week_votes.huddle_id
      and mine.status = 'joined'
  )
);

grant select, insert, update, delete on public.huddle_prompt_responses to authenticated;
grant select, insert, delete on public.huddle_response_likes to authenticated;
grant select, insert, update, delete on public.huddle_response_replies to authenticated;
grant select, insert, update on public.huddle_week_votes to authenticated;

create or replace function public.huddle_week_results(target date)
returns table (huddle_id text, vote_count integer, voted boolean)
language sql
stable
security definer
set search_path = public
as $$
  select votes.huddle_id,
         count(*)::integer,
         bool_or(votes.voter_id = auth.uid())
  from public.huddle_week_votes votes
  where votes.week_start = target
  group by votes.huddle_id
$$;

revoke all on function public.huddle_week_results(date) from public;
grant execute on function public.huddle_week_results(date) to authenticated;
