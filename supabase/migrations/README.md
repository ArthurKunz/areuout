# Zum Stand dieses Ordners

**Kurz: dieser Ordner ist nicht die Wahrheit über die Datenbank.** Er ist eine
unvollständige Teilmenge davon. Solange es genau ein Supabase-Projekt gibt, merkt man
davon nichts — der Tag, an dem es weh tut, ist der, an dem eine Staging-Umgebung
gebraucht wird, das Projekt neu aufgesetzt werden muss oder ein Backup zurückgespielt
wird.

Stand 19.09.2026, gezählt gegen `supabase_migrations.schema_migrations` auf der
Live-Datenbank:

| | Anzahl |
|---|---|
| Dateien in diesem Ordner | 51 |
| Migrationen auf der Datenbank | 73 |
| davon **nur** hier, nie angewendet | 0 |

Die Zuordnung der beiden Spalten ist **nicht** über die Dateinamen möglich: 27 Dateien
tragen eine Version, die so auf der Datenbank nicht steht, obwohl ihr Inhalt dort
angewendet ist. Das ist dieselbe Abweichung, die weiter unten für zwei Dateien
beschrieben ist — sie betrifft in Wahrheit deutlich mehr. Wer eine belastbare Zahl
für „nur auf der Datenbank" braucht, muss über `statements` vergleichen, nicht über
die Namen.

Die vier jüngsten Dateien (`20260918214647_add_a_motto_to_a_party.sql`,
`20260918214737_hand_out_the_motto_with_the_invite.sql`,
`20260919112857_add_a_dresscode_to_a_party.sql`,
`20260919112921_hand_out_the_dresscode_with_the_invite.sql`) gehören zum Motto- und zum
Dresscode-Feature und tragen die Versionen, unter denen sie tatsächlich angewendet
wurden — die Regel ganz unten, befolgt.

## Die drei gefährlichen Dateien sind weg

Am 27.08.2026 gelöscht, nachdem sie seit dem 21.08. als Entscheidung offenstanden:

| Gelöschte Datei | Was sie beim Abspielen getan hätte |
|---|---|
| `20260401120000_add_gender_height_relationship.sql` | `gender`, `height`, `relationship` per `add column if not exists` **lautlos** zurückbringen — `gender` steht in CLAUDE.md aus rechtlichen Gründen bei Minderjährigen unter „Not in V1", und die Datenschutzerklärung nennt es ausdrücklich als nicht erhoben |
| `20260402120000_add_hobbies_to_profiles.sql` | dasselbe mit `hobbies` |
| `20260613120000_create_events_and_rsvps.sql` | mit „relation exists" abbrechen. Darin stand außerdem die längst ersetzte Policy `events_select_public USING (true)` — die Fassung, in der jede Party für jeden lesbar war |

Damit kann ein versehentliches `supabase db push` keine Spalte mehr
zurückbringen, die bewusst entfernt wurde.

## Zwei Dateien tragen noch eine andere Version als die Datenbank

`20260602120000_remove_consent_and_explore.sql` liegt auf der Datenbank als
`20260602114136`, `20260602121000_remove_profile_extra_fields.sql` als
`20260602120114`. Beide sind **angewendet**; nur die Nummer im Dateinamen stimmt
nicht. `supabase migration list --linked` zeigt sie deshalb weiterhin als
Abweichung an.

## Warum die Abweichung entstanden ist

Die 22 Migrationen ohne Datei wurden über die Supabase-Oberfläche bzw. per MCP direkt
auf der Datenbank angewendet. Dabei vergibt Supabase die Version selbst und legt keine
Datei an. Der vollständige SQL-Text jeder einzelnen liegt weiterhin auf der Datenbank
in `supabase_migrations.schema_migrations.statements` — verloren ist also nichts, es
steht nur nicht im Repository.

## Wie man das sauber repariert

Ein Befehl, der die Datenbank selbst nicht anfasst, aber die Migrations-Buchführung
neu schreibt — deshalb bewusst nicht nebenbei ausgeführt:

```bash
supabase db pull          # fragt nach dem Datenbank-Passwort
```

Das erzeugt eine Baseline-Migration mit dem aktuellen Schema und markiert sie als
angewendet. Danach:

1. `supabase migration list --linked` erneut ausführen: links und rechts müssen
   danach Zeile für Zeile übereinstimmen.
2. Ergebnis einchecken.

Der erste Schritt der alten Anleitung — die nie angewendeten Dateien löschen — ist
am 27.08.2026 erledigt worden.

## Regel für alles Weitere

Neue Änderungen ab jetzt **immer** als Datei hier anlegen und den Dateinamen mit der
Version verwenden, unter der sie tatsächlich angewendet wird. Die beiden jüngsten
Migrationen (`20260820230141_…`, `20260820230226_…`) sind genau so benannt — ihre
Dateinamen tragen die Versionsnummern, die auf der Datenbank stehen, nicht die
Uhrzeit, zu der sie geschrieben wurden.

## Warum zum Fragen-Feature keine Migration hier liegt

Die Fragen (Version 1.4.0) haben keine eigenen Tabellen bekommen. Eine Frage ist
eine Zeile in `pools` mit `type = 'text_only'`, eine Antwort eine Zeile in
`pool_responses` mit `option_id = null`. Beides sah die Datenbank schon vor:
`pools_type_check` erlaubt `'text_only'` seit der ersten Pools-Migration,
`text_response` steht samt Längen-CHECK in `pool_responses`,
`get_pool_responses_by_event` gibt den Freitext heraus und
`set_single_pool_response` schreibt den Antwortwechsel in einer Transaktion.

Wer also nach einer Tabelle `questions` sucht, sucht vergeblich — die Trennung der
beiden Features passiert im Code, in `features/parties/services/questions.service.ts`
und im Typfilter in `pools.service.ts`.

## Die beiden Mitbring-Migrationen

**Entfernt in Schritt 12 des Redesigns.** `20261011114515_drop_the_mitbring_list.sql`
löscht beide Tabellen und beide RPCs wieder. Sie lief am 11.10.2026 im SQL-Editor, nach
dem Merge in `main` und erst, als das Vercel-Deployment auf Ready stand, weil die alte
App bis dahin daraus las. Details im Abschnitt zu Schritt 12 unten. Die beiden Dateien
unten bleiben als Geschichte stehen. Ein erneutes Abspielen in Namensreihenfolge legt
die Tabellen an und löscht sie wieder.

`20260919132250_create_the_mitbring_list.sql` und
`20260919132303_hand_out_the_mitbring_list_and_its_claims.sql` (Version 1.5.0) legen
`mitbring_items` und `mitbring_claims` an, samt RLS und den beiden RPCs. Die
Dateinamen tragen die Versionen, unter denen sie tatsächlich angewendet wurden —
so, wie die Regel oben es verlangt.

Das Stück, das beim Lesen leicht untergeht: `mitbring_claims.event_id` ist
absichtlich verdoppelt, damit `unique (event_id, claimed_by)` „eine Beanspruchung
pro Person und Party" halten kann. Abgesichert wird diese Verdopplung durch den
zusammengesetzten Fremdschlüssel auf `(item_id, event_id)` — ohne ihn liesse sich
die Regel mit einer fremden `event_id` umgehen.

## Die beiden Create-Party-Migrationen

`20261003201436_add_create_party_function.sql` und
`20261003201448_cap_polls_and_options.sql` (Schritt 3 des Redesigns) legen
`create_party` an — Party, Umfragen samt Optionen und Fragen in einem atomaren
Aufruf — und die beiden Trigger, die höchstens 5 Umfragen und 5 Fragen pro Party und
höchstens 10 Optionen pro Umfrage zulassen. Die Dateinamen tragen die Versionen, unter
denen sie tatsächlich angewendet wurden — so, wie die Regel oben es verlangt. Warum es
so gebaut ist, steht in `SCHEMA.md`, Abschnitt 9.

## Die Edit-Party-Migration

`20261004164021_add_update_party_function.sql` (Schritt 4 des Redesigns) legt
`update_party` an — das Gegenstück zu `create_party` für das neue Bearbeiten-Formular:
Party, Umfragen samt Optionen und Fragen in einem atomaren Aufruf. Warum es so gebaut
ist, steht in `SCHEMA.md`, Abschnitt 9.

Die Ausnahme von der Regel oben: Diese Migration wurde am 04.10.2026 im SQL-Editor von
Supabase ausgeführt, nicht über `apply_migration`. Der SQL-Editor trägt nichts in die
Migrationshistorie ein, deshalb steht sie **nicht** in `list_migrations` und hat keine
Version, die der Dateiname tragen könnte. Der Dateiname trägt die Uhrzeit der Datenbank
kurz nach dem Ausführen. Geprüft am selben Tag: der Funktionskörper auf der Datenbank
ist Zeichen für Zeichen derselbe wie in der Datei (gleicher md5 über `prosrc`).

## Die Migrationen zu Schritt 7

`20261005130113_cap_answers_at_25_characters.sql` legt den CHECK
`pool_responses_text_max_25` an — eine Antwort auf eine Frage hat höchstens 25 Zeichen,
bisher hielt das nur die Oberfläche. `20261005130127_add_get_party_poll_data.sql` legt
`get_party_poll_data` an: Umfragen und Fragen samt Stimmen und Antworten, auf einer
privaten Party nur für Mitglieder. `20261005133109_add_get_party_guest_list.sql` legt
`get_party_guest_list` an: die Gästeliste mit vollen Namen für jeden angemeldeten
Betrachter; `get_party_guests` bleibt unverändert.
`20261005161226_revoke_get_party_polls.sql` nimmt `get_party_polls` das `EXECUTE` für
`authenticated`, nachdem Schritt 7 gemergt war — die Funktion gab einem Fremden Fragen,
Optionen und Stimmenzahlen einer privaten Party heraus; `main` rief sie nie auf. Alle
vier über `apply_migration`, die Dateinamen tragen
die Versionen der Datenbank. Warum es so gebaut ist, steht in `SCHEMA.md`, Abschnitt 9a.

## Die Migration vor Schritt 8

`20261005162836_stop_moving_an_rsvp_to_another_party.sql` legt den Trigger
`rsvps_keep_party_and_owner` an: Bei einem UPDATE auf `rsvps` dürfen sich `event_id` und
`user_id` nicht mehr ändern (42501). Vorher ließ `rsvps_update_own` zu, die eigene
Antwort auf eine fremde private Party umzuhängen — damit war man Mitglied und konnte die
Adresse lesen. Der Upsert der App schreibt dieselben Werte zurück und funktioniert
weiter. Über `apply_migration`, der Dateiname trägt die Version der Datenbank. Warum es
so gebaut ist, steht in `SCHEMA.md`, Abschnitt 8.

## Die Migrationen zu Schritt 8 (Beitrittsanfragen)

Sieben Dateien, in der Reihenfolge, in der sie angewendet wurden:

| Datei | Was sie anlegt | Wie angewendet |
|---|---|---|
| `20261005164300_create_join_requests.sql` | Tabelle `join_requests`, RLS, drei Policies, keine Rechte für `anon`, kein INSERT/UPDATE für `authenticated` | `apply_migration` |
| `20261005164336_add_request_to_join_function.sql` | `request_to_join` | `apply_migration` |
| `20261005170000_add_accept_join_request_function.sql` | `accept_join_request` | SQL-Editor |
| `20261005165140_add_get_party_join_requests.sql` | `get_party_join_requests` | `apply_migration` |
| `20261005171000_clean_up_join_requests.sql` | die Trigger `rsvps_drop_join_request` und `events_drop_join_requests_when_public` | SQL-Editor |
| `20261005165800_show_pending_requests_in_map_functions.sql` | `my_status = 'requested'` in `get_my_parties`, `get_explore_parties`, `get_party_detail` | `apply_migration` |
| `20261005165822_say_teilnehmen_when_requesting_a_public_party.sql` | neuer Wortlaut einer Fehlermeldung in `request_to_join` | `apply_migration` |

Das MCP-Werkzeug lehnt Anweisungen mit DELETE ab, deshalb hat Arthur die beiden
Editor-Migrationen selbst im SQL-Editor ausgeführt. Anders als bei der
Edit-Party-Migration oben haben beide ihre Version per INSERT in
`supabase_migrations.schema_migrations` eingetragen bekommen, sie stehen also in
`list_migrations`. Ihre Versionen sind von Hand gewählt und liegen deshalb **nach**
Migrationen, die eigentlich später kamen: Nach Dateinamen sortiert läuft
`accept_join_request` erst nach `get_party_join_requests` und nach der Änderung der
Kartenfunktionen. Keine der drei hängt von einer anderen ab außer von der Tabelle, ein
erneutes Abspielen in Namensreihenfolge geht also. Warum es so gebaut ist, steht in
`SCHEMA.md`, Abschnitt 9b.

## Die Migration zu Schritt 5 (Explore)

| Datei | Was sie ändert | Wie angewendet |
|---|---|---|
| `20261005172101_show_the_full_host_name.sql` | `get_my_parties`, `get_explore_parties`, `get_party_detail` geben den vollen Nachnamen des Hosts zurück, auch ohne Zugang (vorher nur den Anfangsbuchstaben) | `apply_migration` |

Gleiche Rückgabeform, CREATE OR REPLACE, Rechte bleiben. Position, Adresse, `is_exact`
und `my_status` sind unverändert. `private.visible_lastname` bleibt, `get_party_guests`
kürzt weiter. Warum, steht in `SCHEMA.md`, Abschnitt 8.

## Die Migration zum Preis (Schritt 11c)

| Datei | Was sie aendert | Wie angewendet |
|---|---|---|
| `20261008203433_add_an_optional_price_to_a_party.sql` | Spalte `events.price` (`numeric(6,2)`, nullable) samt `events_price_check`; `get_party_detail`, `get_party_by_invite_code`, `create_party` und `update_party` geben den Preis weiter bzw. nehmen ihn entgegen | SQL-Editor |

Die Ausnahme von der Regel oben, wie schon bei der Edit-Party-Migration: Diese Migration
wurde am 08.10.2026 im SQL-Editor von Supabase ausgefuehrt, nicht ueber `apply_migration`.
Der SQL-Editor traegt nichts in die Migrationshistorie ein, sie steht also **nicht** in
`list_migrations`. Der Dateiname traegt die Uhrzeit der Datenbank kurz nach dem Ausfuehren
(`20261008203433`).

Drei Dinge, die beim Lesen leicht untergehen:

1. **Alle vier Funktionen per DROP + CREATE.** Weder eine `RETURNS TABLE`-Form noch eine
   Parameterliste laesst sich mit `create or replace` aendern. Vorher dreifach geprueft und
   leer: `pg_depend`, die Rumpftexte aller uebrigen Funktionen, alle Views, alle Policies
   und alle Spalten-Defaults nennen keine der vier. Deshalb kein `cascade`.
2. **Der DROP nimmt die Grants mit.** `get_party_by_invite_code` ist dabei die
   gefaehrliche: sie haelt `EXECUTE` fuer `anon` **und** fuer `PUBLIC`, und sie ist als
   einzige der vier auf `search_path = public` statt `''` gesetzt. Ohne beides ist die
   Einladungsseite ohne Konto tot. Vor und nach der Migration wurden Owner, SECURITY,
   `search_path`, Volatilitaet, Sprache und ACL aller vier verglichen; sie sind identisch.
3. **Die CHECK ist nicht bloss Doppelung der Oberflaeche.** Die alte App schreibt `events`
   direkt ueber PostgREST, nicht ueber `create_party`/`update_party` — die Validierung in
   den Funktionen allein wuerde sie gar nicht erreichen. `price = 0` wird abgelehnt: "kein
   Preis" ist `NULL`, und 0 waere ein zweiter Weg, dasselbe zu sagen.

`p_price` steht als **letzter** Parameter und hat `DEFAULT NULL`, damit ein Aufruf ohne ihn
weiterhin aufloest. Weil die alte Funktion gedroppt und nicht daneben stehen gelassen wird,
gibt es keine Ueberladung und damit kein "function is not unique". Warum es so gebaut ist,
steht in `SCHEMA.md`, Abschnitte 8 und 9.

## Die Migration zum Enddatum (Schritt 11c)

| Datei | Was sie aendert | Wie angewendet |
|---|---|---|
| `20261008205110_cap_a_party_end_at_30_days.sql` | `create_party` und `update_party` lehnen ein `ends_at` ab, das mehr als 30 Tage nach `event_date` liegt | SQL-Editor |

Wieder im SQL-Editor ausgefuehrt, der Dateiname traegt die Uhrzeit der Datenbank kurz
danach (`20261008205110`); sie steht also nicht in `list_migrations`.

Gleiche Signatur wie vorher, also `create or replace`: kein DROP, keine Grants in Gefahr,
Owner, SECURITY, `search_path` und ACL vorher und nachher verglichen und identisch.
Geaendert ist in beiden Funktionen genau ein Block.

Der Grund: Bis Schritt 11c war `ends_at` eine reine Uhrzeit, die der Client auf einen Tag
rechnete -- ein Ende lag damit immer innerhalb eines Tages nach dem Start, ein absurd
weit entferntes war gar nicht eingebbar. Seit der Host das Enddatum selbst waehlt, schon.
Und das trifft die 24-Stunden-Regel: `private.party_visible_until` zaehlt ab dem **Ende**,
eine Party mit einem Ende in drei Monaten stuende drei Monate lang auf der Karte.

Warum keine CHECK auf der Tabelle: Eine CHECK ueber zwei Spalten wuerde auch fuer die alte
App gelten, die `events` direkt ueber PostgREST schreibt und `ends_at` weiterhin nach der
alten Regel bildet; ein Speichern koennte dort an einer Party scheitern, die bei ihrer
Anlage erlaubt war. Bestehende Zeilen werden so oder so nicht angefasst. Gespiegelt von
`MAX_PARTY_DAYS` in `features/create-party/draft.ts`, siehe die harte Regel in
`CLAUDE.md`. Warum es so gebaut ist, steht in `SCHEMA.md`, Abschnitt 9.

## Die Migration zu Schritt 8, Phase 2b (Anfragen in der App)

| Datei | Was sie ändert | Wie angewendet |
|---|---|---|
| `20261005175531_answer_party_has_room_only_for_yourself.sql` | `party_has_room` antwortet nur noch für die eigene ID, eine fremde bekommt immer `false` | `apply_migration` |

Gleiche Signatur, Sprache und `search_path`, Rechte und Policies bleiben. Alle Aufrufer
übergeben schon die eigene ID. Warum, steht in `SCHEMA.md`, Abschnitt 9b.

## Die Migrationen zu Schritt 12 (Aufräumen)

Geschrieben am 09.10.2026, angewendet zwischen dem 09.10. und dem 11.10.2026. Die
Dateinamen tragen seither die Version, unter der jede in
`supabase_migrations.schema_migrations` steht. Zu jeder Datei außer der Mitbring-Löschung
liegt ein Rollback in `supabase/rollbacks/` mit demselben Namen. Er liegt bewusst nicht
hier, weil die Supabase CLI jede `.sql`-Datei in diesem Ordner als Migration abspielen
würde.

| Datei | Was sie ändert | Wie angewendet | Version |
|---|---|---|---|
| `20261009173711_hide_the_address_24_hours_after_a_party_ends.sql` | `get_party_detail`: ab `party_visible_until` für Nicht-Hosts keine Adresse, verwischter Punkt | `apply_migration` | echt, von `apply_migration` vergeben |
| `20261009173733_hide_the_address_columns_of_events.sql` | `events`: SELECT nur noch spaltenweise, ohne `location`, `lat`, `lng` | `apply_migration` | echt, von `apply_migration` vergeben |
| `20261009180100_stop_handing_out_the_address_with_the_invite_code.sql` | `get_party_by_invite_code` ohne `location`, ohne `c_assumed_hours`, nicht mehr für PUBLIC | SQL-Editor (der Rumpf enthält ein DELETE) | von Hand gewählt, per INSERT eingetragen |
| `20261009180300_drop_a_removed_guests_votes_and_answers.sql` | Trigger `rsvps_drop_pool_responses`: ein entfernter Gast verliert Stimmen und Antworten | SQL-Editor (DELETE) | von Hand gewählt, per INSERT eingetragen |
| `20261011114515_drop_the_mitbring_list.sql` | löscht `mitbring_items`, `mitbring_claims` und ihre zwei RPCs | SQL-Editor, nach dem Merge, Deployment auf Ready | Uhrzeit der Datenbank kurz nach dem Ausführen, per INSERT eingetragen |

Die beiden `apply_migration`-Dateien trugen bis zum 11.10.2026 die Platzhalter
`20261009180000` und `20261009180200` und sind auf ihre echten Versionen umbenannt, die
Rollbacks mit ihnen. Der SQL-Editor trägt nichts in die Migrationshistorie ein. Für die
drei Editor-Migrationen wurde die Version deshalb am 11.10.2026 nachträglich per INSERT
von Version und Name in `supabase_migrations.schema_migrations` eingetragen, wie bei
`20261005170000` und `20261005171000` oben. Wann `180100` und `180300` genau liefen, ist
nicht festgehalten. Ihre Platzhalter liegen nach den beiden `apply_migration`-Versionen
und bleiben deshalb als von Hand gewählte Versionen stehen. Die Mitbring-Löschung trug
den Platzhalter `20261009170000`, der vor alle anderen sortierte, obwohl sie als letzte
lief. Sie heißt jetzt nach der Uhrzeit der Datenbank kurz danach. Durch die Umbenennung
läuft die Spaltensperre von `events` beim erneuten Abspielen vor
`get_party_by_invite_code`, nicht mehr danach. Die Funktion ist SECURITY DEFINER und
liest `events` als Owner, die Spaltenrechte treffen sie also nicht.

`20261009173711` und `20261009180100` prüfen vorher per md5, dass der Funktionsrumpf auf
der Datenbank noch der vom 09.10.2026 ist, und brechen sonst ab. Getestet in
zurückgerollten Transaktionen auf der Live-Datenbank: 24-Stunden-Grenze für Gast, Host
und Fremden; Einladungscode als anon und als Fremder; Anlegen, Bearbeiten,
Link-Zurücksetzen, RSVP und Abstimmen mit den neuen Spaltenrechten. Warum es so gebaut
ist, steht in `SCHEMA.md`, Abschnitte 2, 4, 8 und 9a.

## Die Migrationen aus dem Final Review von Schritt 12

Geschrieben und angewendet am 12.10.2026. Zu jeder Datei liegt ein Rollback mit demselben
Namen in `supabase/rollbacks/`.

| Datei | Was sie ändert | Wie angewendet | Version |
|---|---|---|---|
| `20261012140000_drop_invite_opens_on_link_reset_and_removal.sql` | Trigger `events_drop_invite_opens` und `rsvps_drop_invite_open`: Link-Reset und Entfernen eines Gasts löschen seine `invite_opens`-Zeilen | SQL-Editor (der Rumpf enthält ein DELETE) | von Hand gewählt, per INSERT eingetragen |
| `20261012171505_add_get_party_invite_code.sql` | `get_party_invite_code`: der Host liest seinen Einladungscode, sonst niemand, anon gar nicht | `apply_migration` | echt, von `apply_migration` vergeben |
| `20261012173022_hide_the_invite_code_of_events.sql` | `events`: SELECT auf `invite_code` für `authenticated` entzogen | `apply_migration`, nach dem Merge (`13f47f4`), Deployment auf Ready | echt, von `apply_migration` vergeben; Platzhalter war `20261012180000` |
| `20261012171512_check_the_background_url_of_events.sql` | CHECK `events_background_url_check`: `background_url` ist null, ein Preset `/backgrounds/bg-N.jpg` oder eine Datei im Bucket `event-backgrounds` dieses Projekts | `apply_migration`, NOT VALID und VALIDATE | echt, von `apply_migration` vergeben |

Für Editor-Migrationen muss das INSERT in `supabase_migrations.schema_migrations` als
zweite, eigene Anweisung ausgeführt werden; die Migrationsdatei enthält es nicht.

Getestet vorher in einer zurückgerollten Transaktion auf der Live-Datenbank: Entfernen
nimmt nur dem Entfernten den Zugang, erneutes Öffnen des Links gibt ihn zurück,
Bearbeiten ohne neuen Code lässt `invite_opens` stehen, nach dem Link-Reset sieht ein
Fremder die Adresse nicht mehr, ein Gast mit Zusage schon. Nach dem Ausführen per md5
geprüft: die Funktionsrümpfe auf der Datenbank sind dieselben wie in der Datei. Warum es
so gebaut ist, steht in `SCHEMA.md`, Abschnitt zu `private.invite_opens`.

## Die Migrationen zu Schritt 13b (Melden und Blockieren)

Geschrieben und angewendet am 14.10.2026. Zu jeder Datei liegt ein Rollback mit demselben
Namen in `supabase/rollbacks/`. Zurückrollen in umgekehrter Reihenfolge: `233956`,
`201200`, `200600`, `200539`, `200517`.

| Datei | Was sie ändert | Wie angewendet | Version |
|---|---|---|---|
| `20261014200517_create_blocks.sql` | Tabelle `blocks` (RLS, SELECT und DELETE der eigenen Zeilen, kein INSERT, nichts für anon), `private.has_blocked`, `private.is_blocked_between`, `get_my_blocked_users` | `apply_migration` | echt, von `apply_migration` vergeben |
| `20261014200539_create_reports.sql` | Tabelle `reports` (RLS ohne Policy, keine Rechte für anon und authenticated), Trigger `reports_cap_per_day`, `submit_report` | `apply_migration` | echt, von `apply_migration` vergeben |
| `20261014200600_add_block_and_unblock.sql` | `block_user` (räumt Anfragen, Zusagen und `invite_opens` zwischen den beiden ab) und `unblock_user` | SQL-Editor (der Rumpf enthält DELETE) | von Hand gewählt, per INSERT eingetragen |
| `20261014201200_hide_blocked_people.sql` | `get_explore_parties`, `get_my_parties`, `get_party_detail`, `get_party_guest_list`, `get_party_poll_data` verstecken einseitig; `request_to_join`, `can_rsvp_to_event`, `private.has_party_access` sperren in beide Richtungen | `apply_migration` | echt, von `apply_migration` vergeben |
| `20261014233956_email_new_reports.sql` | pg_net, `private.email_new_report` und Trigger `reports_email_new`: jede neue Meldung ruft die Edge Function `report-email` auf, die Arthur über Resend eine Mail schickt | `apply_migration`, angewendet am 15.10.2026 | echt, von `apply_migration` vergeben; Platzhalter war `20261015000000` |

`apply_migration` hat die Kommentare der Dateien nicht mitbekommen, nur die Anweisungen.
`20261014201200` prüft vorher per md5, dass die acht Funktionsrümpfe noch die vom
14.10.2026 sind. Danach per md5 geprüft: alle Rümpfe auf der Datenbank, auch die von
`block_user` und `unblock_user`, sind dieselben wie in den Dateien, und der Rollback stellt
die acht alten Rümpfe Zeichen für Zeichen wieder her. Owner, SECURITY, `search_path` und
Rechte sind unverändert. `get_party_guests` ist übersprungen, die App ruft es nicht mehr
auf. Getestet in zurückgerollten Transaktionen auf der Live-Datenbank als Blockierender,
Blockierter und Fremder. Warum es so gebaut ist, steht in `SCHEMA.md`, Abschnitt 9c.

`20261014233956` gehört zur dritten Sitzung von 13b (15.10.2026). Dazu kommen zwei Dinge,
die keine Migration sind und beim Zurückrollen von Hand weg müssen: die Edge Function
`supabase/functions/report-email` (per MCP mit `verify_jwt = false` deployt) und das
Geheimnis, das im Vault als `report_email_secret` und in den Edge-Function-Secrets als
`REPORT_EMAIL_SECRET` liegt. Die beiden REVOKEs auf `net` wirken nicht (`supabase_admin`
vergibt die Rechte selbst), siehe SCHEMA.md 9c. Danach per md5 geprüft: der Rumpf von
`private.email_new_report` auf der Datenbank ist derselbe wie in der Datei. Getestet in
zurückgerollten Transaktionen (Tageslimit: 20 Zeilen, 20 Anfragen, die 21. abgelehnt;
fehlendes Vault-Geheimnis: Meldung trotzdem gespeichert) und live mit einem kurzlebigen
Testkonto: falsches Geheimnis ergibt 403 und keine Mail, ungültiger Resend-Key ergibt 502
und keine Mail, beide Male ist die Meldung gespeichert; mit richtigem Key genau eine Mail
mit dem geplanten Inhalt. Testzeilen und Testkonto danach gelöscht, 0 Zeilen übrig.

## Die Migrationen zu Push (Commit 2 und 5 der Stores)

Zu jeder Datei liegt ein Rollback mit demselben Namen in `supabase/rollbacks/`. Zurückrollen
in umgekehrter Reihenfolge: `130000`, `120000`, `110000`, `104449`, `103803`, `20261025130000`.
`120000` erst, wenn `RequestsPage` wieder direkt löscht und `join_requests_delete_host`
wieder steht (Rollback von `130000`), sonst kann kein Host mehr ablehnen.

| Datei | Was sie ändert | Wie angewendet | Version |
|---|---|---|---|
| `20261025130000_create_push_tokens.sql` | Tabelle `push_tokens` (RLS, SELECT und DELETE der eigenen Zeilen, kein INSERT/UPDATE, nichts für anon), `register_push_token` | SQL-Editor (der Rumpf enthält DELETE), am 25.10.2026 | von Hand gewählt, per INSERT eingetragen |
| `20261026103803_add_queue_push.sql` | `private.queue_push`: prüft Empfänger, Gerät, Blockierung, Party-Ende und Vault-Geheimnis und reiht den Aufruf von `send-push` über pg_net ein; fängt jeden Fehler ab | `apply_migration`, am 26.10.2026 | echt, von `apply_migration` vergeben; Platzhalter war `20261026100000` |
| `20261026104449_push_new_join_requests.sql` | Trigger `join_requests_push_new` (`private.push_new_join_request`): neue Anfrage pusht den Host | `apply_migration`, am 26.10.2026 | echt, von `apply_migration` vergeben; Platzhalter war `20261026100100` |
| `20261026110000_push_accepted_join_requests.sql` | `accept_join_request` pusht am Ende die angenommene Person | SQL-Editor (der Rumpf enthält DELETE), am 26.10.2026 | von Hand gewählt, per INSERT eingetragen |
| `20261026120000_add_decline_join_request.sql` | neue Funktion `decline_join_request` (nur der Host, löscht die Anfrage, pusht die Person); ersetzt das direkte DELETE in `RequestsPage` | SQL-Editor (der Rumpf enthält DELETE), am 26.10.2026 | von Hand gewählt, per INSERT eingetragen |
| `20261026130000_drop_join_requests_delete_host.sql` | Policy `join_requests_delete_host` weg, DELETE auf `join_requests` für authenticated entzogen; Ablehnen geht nur noch über `decline_join_request` | SQL-Editor (enthält DELETE), am 26.10.2026, nach dem Deploy von `bb12059` | von Hand gewählt, per INSERT eingetragen |

Dazu kommt, was keine Migration ist und beim Zurückrollen von Hand weg muss: das
Geheimnis `push_secret` im Vault (am 26.10.2026 in der Datenbank erzeugt, derselbe Wert wie
`PUSH_SECRET` der Edge Function `send-push`). Nach jeder Migration vom 26.10.2026 per md5
geprüft: die Rümpfe auf der Datenbank sind dieselben wie in den Dateien, der Rollback von
`110000` stellt den alten Rumpf von `accept_join_request` Zeichen für Zeichen wieder her.
Owner `postgres`, SECURITY DEFINER, leerer `search_path`; `queue_push` und die
Trigger-Funktion nur für den Owner ausführbar, `decline_join_request` für authenticated.
Der Advisor zeigt danach nur den erwarteten Eintrag für `decline_join_request` (wie für
`accept_join_request`). Nach `130000` geprüft: keine DELETE-Policy mehr auf `join_requests`,
authenticated hält `rDxtm` statt `rdDxtm`, die Advisors zeigen nichts Neues. Getestet in einer
zurückgerollten Transaktion vorher (direktes DELETE des Hosts geht noch, wie erwartet) und
nachher: direktes DELETE des Hosts ergibt 42501, `decline_join_request`,
`accept_join_request` und `block_user` entfernen die Anfrage, Party löschen nimmt die
Anfragen per Cascade mit. Warum es so gebaut ist, steht in `SCHEMA.md`, Abschnitte 9d und 9e.

## Die Migration zum Löschen der Bilder (Launch Plan, Sitzung 2)

| Datei | Was sie ändert | Wie angewendet | Version |
|---|---|---|---|
| `20261101230652_keep_an_account_while_its_pictures_remain.sql` | Trigger `users_keep_while_files_remain` (BEFORE DELETE auf `auth.users`, `private.refuse_user_delete_while_files_remain`): kein Konto wird gelöscht, solange in `avatars/{id}/` oder `event-backgrounds/{id}/` noch eine Datei liegt (SQLSTATE `PT409`) | `apply_migration`, am 01.11.2026 | echt, von `apply_migration` vergeben |

Rollback: `drop trigger if exists users_keep_while_files_remain on auth.users; drop function
if exists private.refuse_user_delete_while_files_remain();`. Per md5 geprüft: der Text in
`schema_migrations` ist derselbe wie in der Datei. Owner `postgres`, SECURITY DEFINER,
leerer `search_path`, EXECUTE für public, anon und authenticated entzogen; die Advisors
zeigen danach nichts Neues. Getestet vorher (T1, mit der DDL) und nachher (T2) in
zurückgerollten Transaktionen: direktes DELETE und `delete_self` werden mit `PT409`
abgelehnt, solange eine Datei im Ordner liegt; leerer Ordner und Konto ohne Dateien gehen
durch, die Cascade läuft. Danach 0 Testzeilen übrig. Ende zu Ende mit einem Testkonto (E-Mail,
Web, 3 Dateien in 2 Party-Ordnern): alles weg. Google und Apple folgen im Gerätetest. Warum
es so gebaut ist, steht in `SCHEMA.md`, Abschnitt 7.

## Die Migrationen für den Party Agent (Schritt 2, 11.11.2026)

| Datei | Was sie ändert | Wie angewendet | Version |
|---|---|---|---|
| `20261111211832_add_party_agent_foundation.sql` | `private.agent_config`, `private.admins`, `private.agent_runs`, `private.agent_blocked_sources`, `private.agent_candidates` (Entwürfe, nie in `events`), `public.agent_event_details` (RLS an, keine Policy, keine Rechte), `get_agent_event_details`, `private.is_admin`, `private.agent_system_account`, `private.is_agent_event` | `apply_migration`, am 11.11.2026 | echt, von `apply_migration` vergeben |
| `20261111212120_add_a_website_link_to_a_party.sql` | `events.website_url` mit CHECK (nur `https://`, höchstens 500 Zeichen) und `GRANT SELECT (website_url)` | `apply_migration`, am 11.11.2026 | echt |
| `20261111212150_hide_guest_names_on_agent_events.sql` | fünf Namens-Funktionen geben bei Agent-Events keine Zeilen zurück | `apply_migration`, am 11.11.2026 | echt |
| `20261111212215_add_agent_event_rules.sql` | `rsvp_is_open` und beide RSVP-Policies (abgesagtes Agent-Event: keine Zusage), `block_user` lehnt den Systemaccount ab, Melde-Grund `organizer` | `apply_migration`, am 11.11.2026 | echt |

Alle vier vorher in einer zurückgerollten Transaktion auf der Live-Datenbank getestet
(danach 0 Agent-Tabellen übrig) und nachher geprüft: anon und authenticated haben keinen
Zugriff auf die neuen Tabellen und kein USAGE auf `private`, `get_agent_event_details` und
`rsvp_is_open` nur für authenticated, alle 9 Partys nehmen weiter Zusagen an. Die Advisors
zeigen nur die erwarteten neuen Einträge (`agent_event_details` ohne Policy wie `reports`,
die zwei neuen Funktionen für authenticated).

Die Daten dazu (Profil des Systemaccounts, Zeile in `private.agent_config`, Arthur in
`private.admins`) sind keine Migration, weil die IDs nur auf dieser Datenbank gelten;
Arthur trägt sie im SQL Editor ein. Warum es so gebaut ist, steht in `SCHEMA.md`,
Abschnitt 9f, und im Vault unter *Party Agent Database Review*.

## Die Migration für den Admin-Screen des Party Agent (Schritt 4, 13.11.2026)

| Datei | Was sie ändert | Wie angewendet | Version |
|---|---|---|---|
| `20261113200537_add_agent_review.sql` | `am_i_admin`, `get_agent_drafts`, `approve_agent_candidate`, `discard_agent_candidate` (nur authenticated, alle prüfen `private.is_admin()`), `private.queue_admin_push` (nur Owner) | `apply_migration`, am 13.11.2026 | echt |

Vorher in einer zurückgerollten Transaktion auf der Live-Datenbank getestet (Freigeben,
Verwerfen, 42501 für Nicht-Admins, kein EXECUTE für anon), danach erneut geprüft. Die
Advisors zeigen nur die vier neuen Funktionen für authenticated, wie gewollt. Warum es so
gebaut ist, steht in `SCHEMA.md`, Abschnitt 9f.

## Die Migration für Agent-Events in der App (Schritt 5, 14.11.2026)

| Datei | Was sie ändert | Wie angewendet | Version |
|---|---|---|---|
| `20261114184640_add_agent_display.sql` | `get_agent_event_details` mit `going_count`, Trigger `reports_push_organizer` (Push an die Admins bei einer Veranstalter-Meldung auf einem Agent-Event), `get_agent_reports`, `remove_agent_event`, `keep_agent_event` (nur authenticated, alle prüfen `private.is_admin()`) | `apply_migration`, am 14.11.2026 | echt |

Danach in einer zurückgerollten Transaktion auf der Live-Datenbank geprüft: ein Fremder
sieht `going_count` 1 und keine Namen, bekommt 42501 auf die drei Admin-Funktionen; eine
Veranstalter-Meldung reiht zwei Anfragen ein (E-Mail und Push); der Admin sieht die Meldung,
`remove_agent_event` löscht das Event und sperrt die Quelle; anon hat kein EXECUTE. Die
Advisors zeigen nur die drei neuen Funktionen für authenticated, wie gewollt. Rollback:
`supabase/rollbacks/20261114184640_add_agent_display.sql`.

| Datei | Was sie ändert | Wie angewendet | Version |
|---|---|---|---|
| `20261114191338_discard_drafts_of_removed_source.sql` | `remove_agent_event` setzt zusätzlich alle offenen Entwürfe derselben Quelle auf `discarded` (Fund aus dem iPhone-Test) | `apply_migration`, am 14.11.2026 | echt |

Danach in einer zurückgerollten Transaktion geprüft: ein zweiter Entwurf derselben Quelle
steht nach `remove_agent_event` auf `discarded`, Entwürfe anderer Quellen bleiben offen.

## Die Migration für Änderungen und Absagen (Agent-Schritt 6, 14.11.2026)

| Datei | Was sie ändert | Wie angewendet | Version |
|---|---|---|---|
| `20261114192638_add_agent_proposals.sql` | `agent_runs.rechecked` und `.proposals`, Index `agent_candidates_one_open_proposal`, `get_agent_proposals` und `approve_agent_proposal` (nur authenticated, beide prüfen `private.is_admin()`; Push an Gäste über `private.queue_push`) | `apply_migration`, am 14.11.2026 | echt |

Die Advisors zeigen danach nur die zwei neuen Funktionen für authenticated, wie gewollt.

Vorher in einer zurückgerollten Transaktion auf der Live-Datenbank geprüft: ein zweiter
offener Änderungsvorschlag pro Event wird abgewiesen; ein Fremder bekommt 42501 auf beide
Funktionen; die Änderung verschiebt Datum, `starts_on` und Preis und reiht eine Push
(`Geändert: Datum, Uhrzeit, Preis`) an den Gast mit Zusage ein, keine an den mit Absage;
die Absage setzt `cancelled_at`, `rsvp_is_open` ist danach false, Push
`Die Party wurde abgesagt`; ein zweites Freigeben gibt P0002.


## Die Migration für den Zeitplan (Agent-Schritt 7, 15.11.2026)

| Datei | Was sie ändert | Wie angewendet | Version |
|---|---|---|---|
| `20261115205332_schedule_party_agent.sql` | `pg_cron` an; `private.call_party_agent`, `private.finish_agent_run`, `private.expire_agent_candidates` (nur Owner); View `private.agent_cost_by_month`; sechs Cron-Jobs (Mo + Do 13:00–13:50 UTC, stündlich Ablauf) | `apply_migration`, am 15.11.2026 | echt |

Vorher in einer zurückgerollten Transaktion auf der Live-Datenbank geprüft (Fehler-Zeile ohne
Vault-Secret, abgebrochener Aufruf, fehlende Kategorie, eine gebündelte Push, keine Push ohne
Funde). Danach zwei echte Läufe mit einmalig umgestellten Zeiten: alle vier Kategorien und eine
Push; mit kaputtem `ANTHROPIC_API_KEY` vier Fehler-Zeilen und die Push `Agent-Lauf
fehlgeschlagen`. Die Advisors zeigen nichts Neues. Das Vault-Secret `agent_secret` hat Arthur
selbst angelegt.


## Die Migration für den Website-Link (Agent-Schritt 8, 17.11.2026)

| Datei | Was sie ändert | Wie angewendet | Version |
|---|---|---|---|
| `20261117202000_add_the_website_link_to_the_party_functions.sql` | `get_party_detail` gibt `website_url` zurück (nur mit genauem Zugang, wie `location`); `create_party` und `update_party` nehmen `p_website_url` (DEFAULT NULL). `update_party` behält den Link bei NULL (die App-Store-App schickt ihn nicht), `''` löscht ihn | `apply_migration`, am 17.11.2026 | echt |

Danach in einer zurückgerollten Transaktion auf der Live-Datenbank geprüft: Anlegen mit Link,
der Host sieht ihn; ein Speichern ohne `p_website_url` (wie die App-Store-App) behält ihn; ein
Fremder auf der privaten Party bekommt NULL; `http://` scheitert an `events_website_url_check`;
`''` löscht ihn. Die Advisors zeigen nichts Neues. Rollback:
`supabase/rollbacks/20261117202000_add_the_website_link_to_the_party_functions.sql`.


## Die Migration für den Veranstalter (Agent-Schritt 8b, 17.11.2026)

| Datei | Was sie ändert | Wie angewendet | Version |
|---|---|---|---|
| `20261117212113_add_an_organizer_to_a_party.sql` | `events.organizer_name` (CHECK 1–40 Zeichen nach Trim, `GRANT SELECT`); `get_party_detail` gibt sie zurück (wie Motto und Preis); `create_party` und `update_party` nehmen `p_organizer_name` mit derselben Behalten-Regel wie der Website-Link | `apply_migration`, am 17.11.2026 | echt |

Danach in einer zurückgerollten Transaktion auf der Live-Datenbank geprüft: Anlegen mit
Veranstalter (getrimmt); Speichern ohne den Parameter behält Veranstalter und Website; ein
Fremder auf der privaten Party sieht den Veranstalter, aber keine Website; 41 Zeichen werden
abgelehnt; `''` löscht nur den Veranstalter. Rollback:
`supabase/rollbacks/20261117212113_add_an_organizer_to_a_party.sql`.


## Die Migration für das Spaltenrecht des Website-Links (Agent-Schritt 9, 19.11.2026)

| Datei | Was sie ändert | Wie angewendet | Version |
|---|---|---|---|
| `20261119152029_hide_the_website_column_of_events.sql` | Nimmt `GRANT SELECT (website_url)` auf `events` zurück: der Link ist wie `location` nur über `get_party_detail` lesbar (Code-Review Schritt 9) | `apply_migration`, am 19.11.2026 | echt |

Rollback: `supabase/rollbacks/20261119152029_hide_the_website_column_of_events.sql`.

## Die Adresssuche des Agenten über die Datenbank (27.11.2026)

Photon antwortet den Edge Functions seit dem Lauf vom 23.11.2026 mit HTTP 403, der Datenbank aber normal. Der Agent fand deshalb keine Entwürfe mehr.

| Datei | Was sie ändert | Wie angewendet | Version |
|---|---|---|---|
| `20261127155054_geocode_photon_through_the_database.sql` | Erweiterung `http` (Schema `extensions`) und `private.photon_get(url)`: fragt nur Photon ab, Zeitlimit 10 s, für keine API-Rolle ausführbar | `apply_migration`, am 27.11.2026 | echt |
| `20261127155114_fix_photon_get_content_type.sql` | `content::text`, weil `extensions.http` `varchar` liefert | `apply_migration`, am 27.11.2026 | echt |

Rollback: `drop function private.photon_get(text); drop extension http;` (party-agent fällt dann auf den direkten Weg zurück).

## Öffentliche Partys von Hand (17.12.2026)

| Datei | Was sie ändert | Wie angewendet | Version |
|---|---|---|---|
| `20261217161201_pause_party_agent.sql` | Schaltet die sechs Cron-Jobs des KI-Imports ab. Code und Edge Function bleiben | `apply_migration`, am 17.12.2026 | echt |
| `20261217210845_public_party_fields.sql` | Neue Spalten auf `events` (Ticket-Link, Preise, Floors, Genres, Ablauf, Zusatzbilder, `created_by`), Tabelle `party_whatsapp` mit RLS, `create_party`/`update_party` bekommen `p_extras`, `get_party_detail` liefert die neuen Felder. Öffentliche Partys eines Admins laufen über das Konto areuout, die 15 Silvesterpartys sind umgezogen | `apply_migration`, am 17.12.2026, mit einem zusätzlichen Selbsttest am Ende, der sich selbst zurückrollt | echt |

- `p_extras` ist optional: ältere Apps und Android schicken es nicht, dann bleiben die Zusatzfelder, wie sie sind. Wird es geschickt, ersetzt es alle Felder; nur `whatsapp_url` bleibt ohne Schlüssel unverändert.
- Den WhatsApp-Link liest nur: Gastgeber, Admin bei Partys von areuout, Gäste mit `going`.
- Am 17.12.2026 wurden vorher die 52 importierten Events von Hand gelöscht (Sicherung liegt lokal bei Arthur).

Rollback: gleichnamige Dateien in `supabase/rollbacks/`.

## Zusatzfelder auch für private Partys (18.12.2026)

| Datei | Was sie ändert | Wie angewendet | Version |
|---|---|---|---|
| `20261218115754_party_extras_for_private.sql` | Eintritt (alle Preise und Hinweis), Musik und Ablauf gibt es jetzt auch bei privaten Partys. Nur öffentlich bleiben Ticket-Link, Floors, weitere Bilder und Website, `set_party_extras` leert sie bei privaten Partys. Der Ablauf muss zeitlich der Reihe nach gehen | `apply_migration`, am 18.12.2026 | echt |
| `20261218115821_schedule_order_after_midnight.sql` | Nach dem Sprung über Mitternacht dürfen nur noch Zeiten vor 12:00 folgen (`22:00 → 01:00 → 23:00` wird abgelehnt) | `apply_migration`, am 18.12.2026 | echt |
| `20261218122121_all_party_extras_for_private.sql` | Auch Ticket-Link, Floors, weitere Bilder und Website gibt es jetzt bei privaten Partys. Damit sind alle Zusatzfelder bei beiden Partytypen gleich | `apply_migration`, am 18.12.2026 | echt |

- Nach den ersten beiden Dateien getestet am 18.12.2026: private Party behält Preise, Musik und Ablauf, Ticket-Link, Floors und Website sind leer. `20:00 → 19:00`, `09:00 → 08:00` und `22:00 → 01:00 → 23:00` werden abgelehnt, `22:00 → 22:00 → 01:00 → 04:00` geht.
- Die App prüft die Reihenfolge mit derselben Regel (`PartyDraft.scheduleIsOrdered`).
- Nach `20261218122121` getestet am 18.12.2026: private Party behält Ticket-Link, Floors, Website, Preise, Musik und Ablauf.

Rollback: `supabase/rollbacks/20261218115754_party_extras_for_private.sql` (die ersten beiden Dateien) und `supabase/rollbacks/20261218122121_all_party_extras_for_private.sql`.

## Partys ohne Konto, Zahlen zum Wachstum (25.12.2026)

| Datei | Was sie ändert | Wie angewendet | Version |
|---|---|---|---|
| `20261227162420_growth_guest_mode.sql` | `get_public_parties`/`get_public_party` geben Partys, die areuout listet, ohne Konto heraus. `count_event` zählt pro Tag ohne Kennung, `get_growth_stats` nur für Admins. | `apply_migration`, am 27.12.2026 (lokal getestet am 26.12.2026) | echt |

- Private Partys und öffentliche Partys von Nutzern bleiben ohne Konto unsichtbar.
- Erst die Migration, dann die App veröffentlichen. Ohne sie zeigt die App ohne Konto wie bisher die Startseite.

Rollback: gleichnamige Datei in `supabase/rollbacks/`.

## Push an Freunde bei einer neuen Party (25.12.2026)

| Datei | Was sie ändert | Wie angewendet | Version |
|---|---|---|---|
| `20261227162611_push_new_party_to_friends.sql` | Bestätigte Freunde bekommen `Lena hat eine Party erstellt`, darüber der Titel der Party. Höchstens einmal in 24 Stunden pro Gastgeber (`private.new_party_pushes`), nicht für Partys, die areuout listet | `apply_migration`, am 27.12.2026 | echt |

- Der einzige Push mit einem Namen auf dem Sperrbildschirm (Arthurs Entscheidung, 25.12.2026).
- Der Datenschutztext muss mit der Migration zusammen live gehen.

Rollback: gleichnamige Datei in `supabase/rollbacks/`.

## Push an den Host: Zusagen und offene Anfragen (27.12.2026)

| Datei | Was sie ändert | Wie angewendet | Version |
|---|---|---|---|
| `20261227162613_push_the_host_about_answers.sql` | `3 neue Zusagen` gebündelt, höchstens eine Mitteilung pro Stunde und Party; `2 Anfragen warten auf deine Antwort` nach 24 Stunden, kurz vor der Party nach 3. Job `host-pushes` alle 10 Minuten von 7 bis 20 Uhr UTC | `apply_migration`, am 27.12.2026 | echt |

- Beide ohne Namen. Beim ersten Lauf erinnert der Job auch an Anfragen, die schon länger offen sind.
- Der Datenschutztext muss mit der Migration zusammen live gehen.

Rollback: gleichnamige Datei in `supabase/rollbacks/`.
