-- A guest can withdraw their own open join request: tapping `Angefragt` again in the app
-- (Arthur 2026-12-14). Until now join_requests had no delete policy, so the delete did nothing.
create policy join_requests_delete_own on public.join_requests
  for delete to authenticated
  using (user_id = (select auth.uid()));
