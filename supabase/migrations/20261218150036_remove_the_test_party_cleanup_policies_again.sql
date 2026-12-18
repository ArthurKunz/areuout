-- Die beiden Policies aus 20261218145951. Die sechs Bilder der Test-Partys vom 18.12.2026
-- sind über die Storage-API entfernt, das Recht fällt damit weg. anon hat auf
-- storage.objects danach wieder gar nichts — nachgeprüft über pg_policies: keine Policy
-- für anon.
drop policy if exists "tmp_cleanup_test_party_pictures" on storage.objects;
drop policy if exists "tmp_cleanup_read_test_party_pictures" on storage.objects;
