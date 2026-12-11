-- Campus forums, posts, likes, comments, and covers.
-- Safe to run more than once. Seeded forums have no members and no posts.
-- Reports use the existing public.reports table.
-- Review saved reports in the Supabase table editor. The review inbox is
-- huddle.together.app@gmail.com once an email provider is connected.

create table if not exists public.forums (
  id uuid primary key default gen_random_uuid(),
  name text not null check (char_length(name) between 2 and 60),
  slug text not null unique check (slug ~ '^[a-z0-9]+$'),
  description text not null default '',
  category text not null,
  cover_path text,
  featured_prompt text not null default '',
  featured_label text not null default 'Opening question',
  created_by uuid references public.profiles (id) on delete set null,
  created_at timestamptz not null default now()
);

create table if not exists public.forum_members (
  user_id uuid not null references public.profiles (id) on delete cascade,
  forum_id uuid not null references public.forums (id) on delete cascade,
  status text not null default 'joined' check (status in ('joined', 'left')),
  primary key (user_id, forum_id)
);

create table if not exists public.forum_posts (
  id uuid primary key default gen_random_uuid(),
  forum_id uuid not null references public.forums (id) on delete cascade,
  author_id uuid not null references public.profiles (id) on delete cascade,
  body text not null check (char_length(body) between 1 and 2000),
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);

create table if not exists public.forum_likes (
  post_id uuid not null references public.forum_posts (id) on delete cascade,
  user_id uuid not null references public.profiles (id) on delete cascade,
  primary key (post_id, user_id)
);

create table if not exists public.forum_comments (
  id uuid primary key default gen_random_uuid(),
  post_id uuid not null references public.forum_posts (id) on delete cascade,
  parent_id uuid references public.forum_comments (id) on delete cascade,
  author_id uuid not null references public.profiles (id) on delete cascade,
  body text not null check (char_length(body) between 1 and 1000),
  created_at timestamptz not null default now()
);

create or replace function public.prepare_forum()
returns trigger
language plpgsql
security definer
set search_path = public
as $$
begin
  if auth.uid() is not null then
    new.created_by := auth.uid();
  end if;
  return new;
end;
$$;

drop trigger if exists forums_prepare on public.forums;
create trigger forums_prepare
  before insert on public.forums
  for each row execute function public.prepare_forum();

create or replace function public.join_forum_creator()
returns trigger
language plpgsql
security definer
set search_path = public
as $$
begin
  if new.created_by is not null then
    insert into public.forum_members (user_id, forum_id, status)
    values (new.created_by, new.id, 'joined')
    on conflict (user_id, forum_id) do update set status = 'joined';
  end if;
  return new;
end;
$$;

drop trigger if exists forums_join_creator on public.forums;
create trigger forums_join_creator
  after insert on public.forums
  for each row execute function public.join_forum_creator();

create or replace function public.forum_directory()
returns table (
  id uuid,
  name text,
  slug text,
  description text,
  category text,
  cover_path text,
  featured_prompt text,
  featured_label text,
  member_count integer,
  joined boolean,
  last_active timestamptz
)
language sql
stable
security definer
set search_path = public
as $$
  select
    forums.id,
    forums.name,
    forums.slug,
    forums.description,
    forums.category,
    forums.cover_path,
    forums.featured_prompt,
    forums.featured_label,
    coalesce(counts.member_count, 0)::integer,
    exists (
      select 1 from public.forum_members mine
      where mine.forum_id = forums.id
        and mine.user_id = auth.uid()
        and mine.status = 'joined'
    ),
    activity.last_active
  from public.forums
  left join (
    select forum_id, count(*)::integer as member_count
    from public.forum_members
    where status = 'joined'
    group by forum_id
  ) counts on counts.forum_id = forums.id
  left join (
    select forum_id, max(created_at) as last_active
    from public.forum_posts
    group by forum_id
  ) activity on activity.forum_id = forums.id
  order by forums.name;
$$;

create or replace function public.forum_posts_for(target uuid)
returns table (
  id uuid,
  forum_id uuid,
  body text,
  created_at timestamptz,
  is_mine boolean,
  like_count integer,
  liked_by_me boolean,
  comment_count integer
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
    (select count(*)::integer from public.forum_comments comments where comments.post_id = posts.id)
  from public.forum_posts posts
  where posts.forum_id = target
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
  comment_count integer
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
    (select count(*)::integer from public.forum_comments comments where comments.post_id = posts.id)
  from public.forum_posts posts
  join public.forums on forums.id = posts.forum_id
  join public.forum_members mine
    on mine.forum_id = posts.forum_id
   and mine.user_id = auth.uid()
   and mine.status = 'joined'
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
  is_mine boolean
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
    (comments.author_id = auth.uid())
  from public.forum_comments comments
  where comments.post_id = target
  order by comments.created_at;
$$;

create or replace function public.join_forum(target uuid)
returns void
language plpgsql
security definer
set search_path = public
as $$
begin
  if auth.uid() is null then
    raise exception 'Sign in before continuing.';
  end if;
  if not exists (select 1 from public.forums where id = target) then
    raise exception 'Unknown forum';
  end if;
  insert into public.forum_members (user_id, forum_id, status)
  values (auth.uid(), target, 'joined')
  on conflict (user_id, forum_id) do update set status = 'joined';
end;
$$;

create or replace function public.leave_forum(target uuid)
returns void
language plpgsql
security definer
set search_path = public
as $$
begin
  if auth.uid() is null then
    raise exception 'Sign in before continuing.';
  end if;
  update public.forum_members
  set status = 'left'
  where user_id = auth.uid() and forum_id = target;
end;
$$;

alter table public.forums enable row level security;
alter table public.forum_members enable row level security;
alter table public.forum_posts enable row level security;
alter table public.forum_likes enable row level security;
alter table public.forum_comments enable row level security;

drop policy if exists forums_select on public.forums;
create policy forums_select on public.forums
for select to authenticated
using (true);

drop policy if exists forums_insert on public.forums;
create policy forums_insert on public.forums
for insert to authenticated
with check (created_by = auth.uid());

drop policy if exists forum_members_select on public.forum_members;
create policy forum_members_select on public.forum_members
for select to authenticated
using (user_id = auth.uid());

drop policy if exists forum_posts_insert on public.forum_posts;
create policy forum_posts_insert on public.forum_posts
for insert to authenticated
with check (
  author_id = auth.uid()
  and exists (
    select 1 from public.forum_members mine
    where mine.user_id = auth.uid()
      and mine.forum_id = forum_posts.forum_id
      and mine.status = 'joined'
  )
);

drop policy if exists forum_posts_update on public.forum_posts;
create policy forum_posts_update on public.forum_posts
for update to authenticated
using (author_id = auth.uid())
with check (author_id = auth.uid());

drop policy if exists forum_posts_delete on public.forum_posts;
create policy forum_posts_delete on public.forum_posts
for delete to authenticated
using (author_id = auth.uid());

drop policy if exists forum_likes_insert on public.forum_likes;
create policy forum_likes_insert on public.forum_likes
for insert to authenticated
with check (user_id = auth.uid());

drop policy if exists forum_likes_delete on public.forum_likes;
create policy forum_likes_delete on public.forum_likes
for delete to authenticated
using (user_id = auth.uid());

drop policy if exists forum_comments_insert on public.forum_comments;
create policy forum_comments_insert on public.forum_comments
for insert to authenticated
with check (
  author_id = auth.uid()
  and exists (
    select 1
    from public.forum_posts posts
    join public.forum_members mine on mine.forum_id = posts.forum_id
    where posts.id = forum_comments.post_id
      and mine.user_id = auth.uid()
      and mine.status = 'joined'
  )
);

drop policy if exists forum_comments_delete on public.forum_comments;
create policy forum_comments_delete on public.forum_comments
for delete to authenticated
using (author_id = auth.uid());

grant select, insert on public.forums to authenticated;
grant select on public.forum_members to authenticated;
grant insert, update, delete on public.forum_posts to authenticated;
grant insert, delete on public.forum_likes to authenticated;
grant insert, delete on public.forum_comments to authenticated;

revoke all on function public.forum_directory() from public;
revoke all on function public.forum_posts_for(uuid) from public;
revoke all on function public.forum_home_feed() from public;
revoke all on function public.forum_comments_for(uuid) from public;
revoke all on function public.join_forum(uuid) from public;
revoke all on function public.leave_forum(uuid) from public;
grant execute on function public.forum_directory() to authenticated;
grant execute on function public.forum_posts_for(uuid) to authenticated;
grant execute on function public.forum_home_feed() to authenticated;
grant execute on function public.forum_comments_for(uuid) to authenticated;
grant execute on function public.join_forum(uuid) to authenticated;
grant execute on function public.leave_forum(uuid) to authenticated;

insert into public.forums (name, slug, description, category, featured_prompt, featured_label)
values
  ('Campus Life', 'campuslife', 'Everyday life on campus.', 'Campus life', 'What is one small thing that made campus feel a little more like yours?', 'From Huddle'),
  ('Music', 'music', 'Songs, shows, and what people are listening to.', 'Music', 'What song feels like this semester for you?', 'From Huddle'),
  ('Gaming', 'gaming', 'Games, co-op plans, and recommendations.', 'Gaming', 'What have you been wanting to play with other people?', 'From Huddle'),
  ('Art', 'art', 'Making things and sharing works in progress.', 'Arts', 'What have you been wanting to make lately?', 'From Huddle'),
  ('Sports', 'sports', 'Playing, watching, and showing up for a game.', 'Sports', 'Are you playing, watching, or both this season?', 'From Huddle'),
  ('Food', 'food', 'Meals, cravings, and places worth the walk.', 'Food', 'What campus meal can you count on when the day runs long?', 'From Huddle')
on conflict (slug) do nothing;

insert into storage.buckets (id, name, public)
values ('forum-covers', 'forum-covers', true)
on conflict (id) do nothing;

drop policy if exists forum_covers_read on storage.objects;
create policy forum_covers_read on storage.objects
for select to public
using (bucket_id = 'forum-covers');

drop policy if exists forum_covers_insert on storage.objects;
create policy forum_covers_insert on storage.objects
for insert to authenticated
with check (
  bucket_id = 'forum-covers'
  and (storage.foldername(name))[1] = auth.uid()::text
);
