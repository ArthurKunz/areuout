-- Rollback for 20261207230820_add_friends_going.sql
drop function if exists public.get_friends_going(uuid[]);
