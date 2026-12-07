-- Rollback für supabase/migrations/20261207222242_push_friend_requests.sql
drop trigger if exists friendships_push on public.friendships;
drop function if exists private.push_friendship();
drop function if exists private.queue_user_push(uuid, uuid, text, jsonb);
drop table if exists private.friend_request_pushes;
