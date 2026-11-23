-- Do not run this for account deletion. The delete-account function removes
-- that person's messages. This script only changes the author link and keeps
-- the message rows.

do $$
declare
  constraint_name text;
begin
  select con.conname into constraint_name
  from pg_constraint con
  join pg_attribute att
    on att.attrelid = con.conrelid
   and att.attnum = any (con.conkey)
  where con.conrelid = 'public.messages'::regclass
    and con.contype = 'f'
    and att.attname = 'author_id';

  if constraint_name is not null then
    execute format('alter table public.messages drop constraint %I', constraint_name);
  end if;
end $$;

alter table public.messages alter column author_id drop not null;

alter table public.messages
  add constraint messages_author_id_fkey
  foreign key (author_id) references public.profiles (id) on delete set null;
