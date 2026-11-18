-- Fixes "infinite recursion detected in policy for relation memberships".
-- Does not drop tables, accounts, or rows. Row Level Security stays enabled.
-- Run this once in the Supabase SQL Editor.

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
