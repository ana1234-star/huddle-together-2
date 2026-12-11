-- Adds the first name used by the new profile setup.
-- Safe to run more than once. It does not drop tables or accounts.

alter table public.profiles
  add column if not exists first_name text not null default '';
