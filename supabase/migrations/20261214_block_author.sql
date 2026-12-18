-- Lets a student block the author of a post, comment, message, or reply.
-- Anonymous screens still do not show the author's name.
-- Run this once in the Supabase SQL editor on the existing project.

create or replace function public.block_author(subject text)
returns void
language plpgsql
security definer
set search_path = public
as $$
declare
  kind text;
  raw_id text;
  target uuid;
  author uuid;
begin
  if auth.uid() is null then
    raise exception 'Sign in before continuing.';
  end if;

  kind := split_part(subject, ':', 1);
  raw_id := split_part(subject, ':', 2);
  if raw_id !~* '^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$' then
    raise exception 'That person cannot be blocked.';
  end if;
  target := raw_id::uuid;

  if kind = 'forum_post' then
    select posts.author_id into author from public.forum_posts posts where posts.id = target;
  elsif kind = 'forum_comment' then
    select comments.author_id into author from public.forum_comments comments where comments.id = target;
  elsif kind = 'huddle_message' then
    select messages.author_id into author from public.messages messages where messages.id = target;
  elsif kind = 'huddle_response' then
    select responses.author_id into author from public.huddle_prompt_responses responses where responses.id = target;
  elsif kind = 'huddle_reply' then
    select replies.author_id into author from public.huddle_response_replies replies where replies.id = target;
  elsif kind = 'prompt_reply' then
    select responses.author_id into author from public.starter_responses responses where responses.id = target;
  else
    raise exception 'That person cannot be blocked.';
  end if;

  if author is null or author = auth.uid() then
    raise exception 'That person cannot be blocked.';
  end if;

  insert into public.blocks (blocker_id, blocked_id)
  values (auth.uid(), author)
  on conflict (blocker_id, blocked_id) do nothing;
end;
$$;

revoke all on function public.block_author(text) from public;
grant execute on function public.block_author(text) to authenticated;

drop function if exists public.forum_posts_for(uuid);
drop function if exists public.forum_home_feed();
drop function if exists public.forum_comments_for(uuid);

create or replace function public.forum_posts_for(target uuid)
returns table (
  id uuid,
  forum_id uuid,
  body text,
  created_at timestamptz,
  is_mine boolean,
  like_count integer,
  liked_by_me boolean,
  comment_count integer,
  author_id uuid
)
language sql
stable
security definer
set search_path = public
as $$
  select
    posts.id,
    posts.forum_id,
    posts.body,
    posts.created_at,
    (posts.author_id = auth.uid()),
    (select count(*)::integer from public.forum_likes likes where likes.post_id = posts.id),
    exists (
      select 1 from public.forum_likes likes
      where likes.post_id = posts.id and likes.user_id = auth.uid()
    ),
    (select count(*)::integer from public.forum_comments comments where comments.post_id = posts.id),
    posts.author_id
  from public.forum_posts posts
  where posts.forum_id = target
    and not exists (
      select 1 from public.blocks
      where blocks.blocker_id = auth.uid()
        and blocks.blocked_id = posts.author_id
    )
  order by posts.created_at desc;
$$;

create or replace function public.forum_home_feed()
returns table (
  id uuid,
  forum_id uuid,
  forum_name text,
  forum_slug text,
  body text,
  created_at timestamptz,
  is_mine boolean,
  like_count integer,
  liked_by_me boolean,
  comment_count integer,
  author_id uuid
)
language sql
stable
security definer
set search_path = public
as $$
  select
    posts.id,
    posts.forum_id,
    forums.name,
    forums.slug,
    posts.body,
    posts.created_at,
    (posts.author_id = auth.uid()),
    (select count(*)::integer from public.forum_likes likes where likes.post_id = posts.id),
    exists (
      select 1 from public.forum_likes likes
      where likes.post_id = posts.id and likes.user_id = auth.uid()
    ),
    (select count(*)::integer from public.forum_comments comments where comments.post_id = posts.id),
    posts.author_id
  from public.forum_posts posts
  join public.forums on forums.id = posts.forum_id
  join public.forum_members mine
    on mine.forum_id = posts.forum_id
   and mine.user_id = auth.uid()
   and mine.status = 'joined'
  where not exists (
    select 1 from public.blocks
    where blocks.blocker_id = auth.uid()
      and blocks.blocked_id = posts.author_id
  )
  order by posts.created_at desc
  limit 20;
$$;

create or replace function public.forum_comments_for(target uuid)
returns table (
  id uuid,
  post_id uuid,
  parent_id uuid,
  body text,
  created_at timestamptz,
  is_mine boolean,
  author_id uuid
)
language sql
stable
security definer
set search_path = public
as $$
  select
    comments.id,
    comments.post_id,
    comments.parent_id,
    comments.body,
    comments.created_at,
    (comments.author_id = auth.uid()),
    comments.author_id
  from public.forum_comments comments
  where comments.post_id = target
    and not exists (
      select 1 from public.blocks
      where blocks.blocker_id = auth.uid()
        and blocks.blocked_id = comments.author_id
    )
  order by comments.created_at;
$$;

revoke all on function public.forum_posts_for(uuid) from public;
revoke all on function public.forum_home_feed() from public;
revoke all on function public.forum_comments_for(uuid) from public;
grant execute on function public.forum_posts_for(uuid) to authenticated;
grant execute on function public.forum_home_feed() to authenticated;
grant execute on function public.forum_comments_for(uuid) to authenticated;
