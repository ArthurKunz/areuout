-- Rollback für 20261205153438_add_the_party_chat.sql: entfernt den Chat ganz, mit allen Nachrichten.

alter publication supabase_realtime drop table public.chat_messages;

drop function public.set_chat_muted(uuid, boolean);
drop function public.mark_chat_read(uuid);
drop function public.set_chat_reaction(uuid, text);
drop function public.delete_chat_message(uuid);
drop function public.send_chat_message(uuid, text);
drop function public.get_chat_summary(uuid);
drop function public.get_chat_messages(uuid, timestamptz, integer);

drop table public.chat_state;
drop table public.chat_reactions;
drop table public.chat_messages;

drop function private.may_use_chat(uuid);
