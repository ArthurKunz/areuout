-- BEFRISTET. Wird in 20261218150036 wieder entfernt.
--
-- Die Test-Partys „Test 1“ und „Test iPhone“ wurden am 18.12.2026 auf Arthurs Wunsch
-- gelöscht. Ihre sechs Bilder bleiben sonst im Speicher liegen: ein SQL-delete verbietet
-- storage.protect_delete() zu Recht, und die DELETE-Policies greifen nur mit der Sitzung
-- des Kontos selbst. Deshalb wie am 27.08.2026: die Namen wortwörtlich aufgezählt, kein
-- Muster. SELECT braucht der Storage-Dienst, um das Objekt vor dem Löschen nachzuschlagen.
create policy "tmp_cleanup_test_party_pictures"
  on storage.objects for delete
  to anon
  using (bucket_id = 'event-backgrounds' and name in (
    '06385f51-ae2f-42b3-b72f-15e95fca5772/425cb510-0530-4cea-a2f4-ca2528021f6f/background-1797517602730.jpg',
    '06385f51-ae2f-42b3-b72f-15e95fca5772/e2f5e46e-62a5-4657-9be5-554f29c493af/background-1797597320523.jpg',
    '06385f51-ae2f-42b3-b72f-15e95fca5772/e2f5e46e-62a5-4657-9be5-554f29c493af/more-0adb4755-c292-4751-856e-32e7e9eb5469.jpg',
    '06385f51-ae2f-42b3-b72f-15e95fca5772/e2f5e46e-62a5-4657-9be5-554f29c493af/more-3966072f-e2ef-46d0-af52-4841892dde92.jpg',
    '06385f51-ae2f-42b3-b72f-15e95fca5772/e2f5e46e-62a5-4657-9be5-554f29c493af/more-86d778fb-c1a8-492e-8e00-a1aee0f5bb06.jpg',
    '06385f51-ae2f-42b3-b72f-15e95fca5772/e2f5e46e-62a5-4657-9be5-554f29c493af/more-a7d8d48f-f4b6-4f04-98f2-bbc932b4fb5d.jpg'));

create policy "tmp_cleanup_read_test_party_pictures"
  on storage.objects for select
  to anon
  using (bucket_id = 'event-backgrounds' and name in (
    '06385f51-ae2f-42b3-b72f-15e95fca5772/425cb510-0530-4cea-a2f4-ca2528021f6f/background-1797517602730.jpg',
    '06385f51-ae2f-42b3-b72f-15e95fca5772/e2f5e46e-62a5-4657-9be5-554f29c493af/background-1797597320523.jpg',
    '06385f51-ae2f-42b3-b72f-15e95fca5772/e2f5e46e-62a5-4657-9be5-554f29c493af/more-0adb4755-c292-4751-856e-32e7e9eb5469.jpg',
    '06385f51-ae2f-42b3-b72f-15e95fca5772/e2f5e46e-62a5-4657-9be5-554f29c493af/more-3966072f-e2ef-46d0-af52-4841892dde92.jpg',
    '06385f51-ae2f-42b3-b72f-15e95fca5772/e2f5e46e-62a5-4657-9be5-554f29c493af/more-86d778fb-c1a8-492e-8e00-a1aee0f5bb06.jpg',
    '06385f51-ae2f-42b3-b72f-15e95fca5772/e2f5e46e-62a5-4657-9be5-554f29c493af/more-a7d8d48f-f4b6-4f04-98f2-bbc932b4fb5d.jpg'));
