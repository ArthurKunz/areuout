import type { LegalDocument, LegalSection } from './types'

// Am 26.08.2026 gegen den Code neu geschrieben — so, wie die Datenschutzerklärung zwei
// Tage zuvor. Die Fassung vom 21.08. hatte zwölf Abschnitte und war an drei Stellen
// überholt, an einer schlicht falsch.
//
// Der Text, auf den sich die gesamte Datensparsamkeit der App stützt: Die Begründung
// dafür, dass kein Geburtsdatum gespeichert wird, lautet "The 16+ minimum lives in the
// terms" — § 3 ist die Stelle, die das trägt. Verschwindet dieser Absatz, muss die
// Entscheidung gegen das Geburtsdatum neu bewertet werden. Dieselbe Regel steht als
// harte Regel in CLAUDE.md.
//
// Belegstellen für alles, was hier über die App behauptet wird:
//
// Am 11.10.2026 an das Redesign angepasst: öffentliche Partys, Explore, Anfragen, kein
// Antwortzwang und kein „Party für dich löschen" mehr.
//
// Am 15.10.2026 Melden und Blockieren ergänzt (Store-Schritt 13b): § 12 sagt, dass für
// solche Inhalte kein Platz ist (Apple 1.2), § 13 beschreibt beides; die E-Mail-Absätze
// zu rechtswidrigen Inhalten (Art. 16 DSA) stehen unverändert dahinter.
//
// Am 02.11.2026 (Launch Plan, Sitzung 3): Apple in § 4 (nur iOS-App, Weiterleitungsadresse),
// der Absatz zur Zustimmung der Eltern in § 3 gestrichen (nicht erforderlich, entschieden
// von Arthur; 16+ bleibt), Menünamen wie in MeScreen.tsx, keine Mails zu Partys mehr.
//
//   Einladungslink        get_party_by_invite_code ist für anon freigegeben, liefert aber
//                         keine Adresse. Ohne Konto zeigt InviteScreen.tsx nur das
//                         AuthSheet. Angemeldet trägt der Aufruf invite_opens ein, und
//                         get_party_detail gibt danach Adresse und genauen Punkt heraus
//   Kein Antwortzwang     PartyDetail.tsx (bar): die Party ist sofort offen, unten ✗,
//                         Teilnehmen und ?. Umfragen einer privaten Party erst mit RSVP
//                         (get_party_poll_data, is_party_member)
//   Explore               get_explore_parties: alle Partys bis 24 h nach dem Ende,
//                         öffentliche wie private, private mit verwischtem Punkt
//   Gästeliste            get_party_guest_list: private Party jeder Angemeldete (bewusst so
//                         gelassen, 11.10.2026), öffentliche Party nur der Host
//                         (private.may_see_guest_list, 28.11.2026)
//   Warteliste            rsvps.status 'waitlisted' nur bei voller Party vor Beginn
//                         (guard_waitlist); promote_waitlist rückt nach, mit Push. Nur in
//                         der iOS-App (Warteliste Plan D4)
//   Anfragen              request_to_join: nur private Partys, höchstens 10 offene;
//                         accept_join_request legt eine Zusage an, Ablehnen löscht
//   Antwort ändern        RsvpControl.tsx — einen Knopf zum Verlassen gibt es nicht mehr,
//                         deleteRsvp ruft nur der Gastgeber auf (GuestsPage.tsx)
//   Party vorbei          isPartyOver in lib/utils.ts (Ende plus 24 Stunden); PartyDetail
//                         blendet dann auf der Einladungsseite Adresse und Antwortleiste aus
//   Chat-Vorschau         app/e/[invite_code]/page.tsx:41 — bewusst OHNE Adresse
//   Gästezahl             events.max_guests, RLS-Policy party_has_room plus Trigger
//                         rsvps_enforce_capacity, Ablehnung mit "Diese Party ist voll."
//   Gast entfernen        features/party-detail/GuestsPage.tsx (deleteRsvp) — der Link
//                         funktioniert danach weiter
//   Umfrageantworten      pool_responses: Mitglieder derselben Party lesen ALLE Antworten,
//                         auch die Freitexte
//   Bildbearbeitung       lib/image.ts — EXIF raus, verkleinert, als JPEG neu kodiert
//   Öffentlicher Speicher Buckets avatars und event-backgrounds, Pfade ohne zufällige
//                         Komponente ({user_id}/avatar-{ms}.jpg)
//   Kontolöschung         delete_self() plus ON DELETE CASCADE über alle sechs Tabellen;
//                         im Free-Tarif gibt es keine automatischen Backups
//   Anmeldung             8 Zeichen, Großbuchstabe, Zahl, Sonderzeichen
//                         (usePasswordValidation.ts), Bestätigungscode per E-Mail,
//                         wahlweise Google. Eine Möglichkeit, die E-Mail-Adresse in der
//                         App zu ändern, gibt es nicht — es gibt keinen Screen dafür
//   Hintergrundmotive     public/backgrounds/bg-1..8.jpg, ausgewählt statt hochgeladen
//                         (COVER_PRESETS, features/create-party/steps/CoverStep.tsx)
//   Melden                submit_report: Party, Antwort (Wortlaut zum Zeitpunkt der
//                         Meldung) oder Person, vier feste Gründe, keine Freitexte;
//                         reports_cap_per_day lässt 20 in 24 Stunden zu. Einstiege:
//                         PartyMenu.tsx, QuestionPage.tsx, ProfilePage.tsx (ReportPrompt)
//   Blockieren            block_user (ProfilePage.tsx): löscht Anfragen, Zusagen und
//                         invite_opens zwischen beiden auf kommenden Partys beider;
//                         get_explore_parties, get_party_detail, Gästeliste und Umfragen
//                         blenden für den Blockierenden aus; can_rsvp_to_event,
//                         request_to_join und has_party_access sperren in beide
//                         Richtungen. Öffentliche Partys bleiben für den Blockierten
//                         sichtbar. unblock_user (MeBlockedScreen.tsx) stellt nichts wieder her
//
// Was der Text bewusst NICHT sagt:
//
//   - Er verspricht nirgends, dass hochgeladene Bilder nur von Berechtigten abgerufen
//     werden können. Seit dem 27.08.2026 kann zwar niemand mehr fremde Bilder AUFLISTEN
//     (Fund A, Migration 20260827100812 — die SELECT-Policies gelten nur noch für den
//     eigenen Ordner), aber beide Buckets sind weiterhin öffentlich: wer die Adresse
//     einer Datei kennt, bekommt sie. § 11 sagt deshalb unverändert genau das.
//   - Er behauptet nicht, Umfragen seien nur für Angemeldete sichtbar — obwohl das seit
//     dem 27.08.2026 auch technisch stimmt: get_party_pools_by_invite_code ist seither
//     für anon gesperrt (Fund D, Migrationen 20260827100530 und ...549). Der Text bleibt
//     wie er ist; eine Zusage, die nicht gebraucht wird, muss nicht in einen Vertrag.
//
// § 13 und § 14 sind keine Kür: Art. 16 und 17 DSA gelten für jeden Hostingdienst. Die
// Ausnahme für Kleinstunternehmen in Art. 19 DSA erfasst nur die Art. 20 bis 24.
//
// Am 07.12.2026 Direktnachrichten ergänzt (Direct Messages Plan, SCHEMA.md 9n): § 1, § 8, § 12
// (Wortfilter), § 13 (Melden, Blockieren, Pfad Einstellungen), § 18 (Löschen).
// Am 06.12.2026 der Chat ergänzt (Chat Plan, SCHEMA.md 9j bis 9l): § 1, § 8 (jetzt „Umfragen
// und Chat"), § 12 (Wortfilter), § 13 (Melden und Blockieren im Chat, keine automatisierte
// Prüfung außer dem Wortfilter), § 14 und § 18. Nur in der iOS-App, nur bei Partys von
// Nutzerinnen und Nutzern (private.may_use_chat), löschen nur eigene Nachrichten.
//
// Am 07.12.2026 das Profil-Redesign ergänzt (SCHEMA.md 9m): § 1, § 9 (Profile, Freunde,
// Personensuche, gemerkte Partys; die Daten von Freunden gelten wie Gästelisten) und § 18
// (Pfad „Profil → Einstellungen → Account verwalten"). Nur in der iOS-App.
//
// Kein Gerichtsstand (gegenüber Verbrauchern unwirksam), keine Verbraucherschlichtung
// (§ 36 VSBG greift nicht, die EU-ODR-Plattform ist seit dem 20.07.2025 abgeschaltet),
// keine Linkhaftung — dieselbe Streichung wie im Impressum am 23.08.
const SECTIONS: LegalSection[] = [
  {
    paragraphs: [
      'Diese Bedingungen regeln die Nutzung von areuout. Mit der Erstellung eines Kontos stimmst du ihnen zu.',
      'Sie beschreiben die App, wie sie ist — jede Regel hier hat eine Entsprechung im Programm, und was das Programm nicht kann, wird hier auch nicht versprochen.',
    ],
  },
  {
    heading: '1. Was areuout ist',
    paragraphs: [
      'areuout ist eine App, mit der du Partys erstellen, per Link teilen und Zu- oder Absagen verwalten kannst. Eine Party ist entweder öffentlich oder privat. Dazu kommen Umfragen, die ein Gastgeber seinen Gästen stellen kann, und in der iOS-App ein Chat für jede Party, Profile, denen du folgen kannst, Direktnachrichten an Freunde und gemerkte Partys.',
      'Anbieter ist Arthur Kunz, Bretschneiderstraße 14, 04229 Leipzig. Das Angebot ist kostenlos und wird ohne Gewinnerzielungsabsicht von einer Privatperson bereitgestellt — es gibt keine Werbung, keine kostenpflichtigen Funktionen und keine Bezahlvorgänge.',
      'Wir sind nicht Veranstalter der über die App organisierten Partys und nicht Vertragspartner zwischen Gastgeber und Gästen. Wir stellen nur das Werkzeug bereit.',
    ],
  },
  {
    heading: '2. Wie der Vertrag zustande kommt',
    paragraphs: [
      'Der Nutzungsvertrag kommt zustande, wenn du ein Konto anlegst und wir es bestätigen — bei der Anmeldung mit E-Mail-Adresse also, sobald du den zugeschickten Bestätigungscode eingibst. Ein Anspruch darauf, ein Konto zu bekommen, besteht nicht.',
      'Vertrags- und Kommunikationssprache ist Deutsch. Den Vertragstext speichern wir nicht für dich; du kannst diese Seite jederzeit aufrufen, ausdrucken oder sichern — auch ohne Konto.',
      'Ein Widerrufsrecht besteht nicht, und zwar nicht, weil wir es ausschließen, sondern weil die Vorschriften dazu diesen Vertrag nicht erfassen: Sowohl die Regeln über Fernabsatzverträge als auch die über Verträge über digitale Produkte (§§ 327 ff. BGB) setzen voraus, dass du einen Preis zahlst oder deine personenbezogenen Daten über die Bereitstellung der App hinaus verarbeitet werden. areuout kostet nichts, und deine Daten werden ausschließlich dafür verarbeitet, dir die App bereitzustellen. Du kannst dein Konto ohnehin jederzeit sofort und ohne Angabe von Gründen löschen — siehe § 18.',
    ],
  },
  {
    heading: '3. Mindestalter',
    paragraphs: [
      'Die Nutzung ist Menschen ab 16 Jahren gestattet. Mit der Anmeldung bestätigst du, dass du mindestens 16 Jahre alt bist.',
      'Wir erheben zur Prüfung kein Geburtsdatum, weil wir so wenig Daten wie möglich speichern wollen. Wir vertrauen auf deine Bestätigung. Erlangen wir Kenntnis davon, dass ein Konto von einer jüngeren Person geführt wird, löschen wir es.',    ],
  },
  {
    heading: '4. Dein Konto',
    paragraphs: [
      'Du legst ein Konto mit einer E-Mail-Adresse und einem Passwort an oder meldest dich mit Google an, in der iOS-App auch mit Apple. Bei der Anmeldung per E-Mail schicken wir dir einen Bestätigungscode; ohne ihn wird das Konto nicht aktiv. Das Passwort muss mindestens acht Zeichen lang sein und einen Großbuchstaben, eine Zahl und ein Sonderzeichen enthalten.',
      'Die E-Mail-Adresse, mit der du dich angemeldet hast, lässt sich in der App nicht ändern — auch nicht, wenn du dich über Google oder Apple angemeldet hast; das Konto hängt dann an der Adresse, die uns der Anbieter übermittelt. Bei Apple kann das eine Weiterleitungsadresse sein, wenn du deine Adresse dort verbirgst; unsere E-Mails erreichen dich dann über Apple. Willst du eine andere Adresse nutzen, musst du das alte Konto löschen und ein neues anlegen.',
      'Deine Zugangsdaten gehören dir allein; gib sie nicht weiter. Für alles, was über dein Konto geschieht, bist du verantwortlich. Hast du den Verdacht, dass jemand anderes Zugriff hat, ändere dein Passwort unter „Profil → Password" und sag uns Bescheid.',
      'Gib bei Vor- und Nachnamen den Namen an, unter dem andere Gäste dich erkennen. Konten, die erkennbar eine andere Person vortäuschen, können wir sperren.',
      'Pro Person ist ein Konto vorgesehen.',
    ],
  },
  {
    heading: '5. Der Einladungslink',
    paragraphs: [
      'Jede Party bekommt einen Link mit einem zufälligen Code. Bei einer privaten Party ist dieser Code der einzige Schutz der Adresse: Wer ihn hat und angemeldet ist, sieht sie, und wir prüfen dabei nicht, ob er eingeladen war.',
      'Wer den Link öffnet, sieht auch ohne Konto Titel, Beschreibung, Datum, Uhrzeit und Hintergrundbild. Die Adresse und die Gästeliste zeigt die App nur angemeldeten Gästen — sie werden nicht bloß ausgeblendet, der Server gibt sie ohne Konto gar nicht erst heraus.',
      'Bist du angemeldet, öffnet der Link die Party direkt, auch eine private. Darunter kannst du zusagen, vielleicht sagen oder absagen. Die Umfragen einer privaten Party siehst du erst, nachdem du geantwortet hast.',
      'Wird der Link in einem Chat geteilt, erzeugt der Messenger daraus eine Vorschau mit Titel, Beschreibung und Hintergrundbild. Die Adresse steht bewusst nicht darin, weil sie sonst in fremden Chatverläufen und auf gesperrten Bildschirmen auftauchen würde.',
      'Ist eine Party vorbei, blendet die App die Adresse aus und nimmt keine Antworten mehr an. Der Link bleibt gültig und zeigt die Party weiterhin als vergangen.',
      'Gib den Link deshalb nur an Menschen weiter, die eingeladen sein sollen. Als Gastgeber bist du dafür verantwortlich, wem du ihn gibst; als Gast dafür, dass du ihn nicht ungefragt weiterleitest.',
      'Angemeldete sehen in der App alle Partys, die noch nicht vorbei sind, öffentliche wie private, auf der Karte und in einer Liste, jeweils mit Titel, Hintergrundbild, Datum, Uhrzeit und dem Namen des Gastgebers.',
      'Bei einer öffentlichen Party sieht jede angemeldete Person auch die Adresse und kann über „Teilnehmen" direkt zusagen.',
      'Bei einer privaten Party zeigt die Karte nur einen ungefähren Punkt. Ohne Link kannst du über „Anfragen" um Zugang bitten. Nimmt der Gastgeber an, bist du zugesagt. Lehnt er ab, verschwindet die Anfrage. Antwortet er nicht, bleibt sie auch nach dem Ende der Party gespeichert, bis er sie ablehnt, die Party gelöscht wird oder du dein Konto löschst. Du kannst höchstens zehn Anfragen gleichzeitig offen haben.',
    ],
  },
  {
    heading: '6. Wenn du eine Party erstellst',
    paragraphs: [
      'Für eine Party ist allein verantwortlich, wer sie erstellt hat — für ihren Ablauf, die Einhaltung von Hausrecht, Nachbarschaftsschutz, Jugendschutz und allen weiteren geltenden Vorschriften. Wir prüfen die Angaben zu einer Party nicht und übernehmen keine Gewähr für ihre Richtigkeit.',
      'Gib als Adresse nur einen Ort an, über den du verfügen darfst. Ist es eine Wohnung, denk daran, wer sie sehen kann: bei einer privaten Party jeder mit dem Link, bei einer öffentlichen Party jede angemeldete Person.',
      'Du kannst deine Party jederzeit ändern oder löschen. Mit dem Löschen verschwinden auch alle Zusagen, Umfragen, Antworten und das Hintergrundbild dieser Party — für alle Gäste, endgültig und ohne Vorwarnung an sie. Überleg dir das, wenn Leute bereits zugesagt haben.',
      'Wie viele Gäste zusagen dürfen, entscheidest du über die Gästezahl. Ist sie erreicht, lehnt die App weitere Zusagen ab.',
    ],
  },
  {
    heading: '7. Wenn du auf eine Einladung antwortest',
    paragraphs: [
      'Deine Antwort (zugesagt, vielleicht, abgesagt oder Warteliste) steht mit deinem Vor- und Nachnamen und deinem Bild beziehungsweise deinen Initialen auf der Gästeliste. Bei einer privaten Party kann diese Liste jede angemeldete Person öffnen, die die Party in der App sieht. Bei einer öffentlichen Party sieht sie nur der Gastgeber.',
      'Ein Anspruch auf einen Platz besteht nicht. Hat der Gastgeber eine Gästezahl gesetzt und ist sie erreicht, wird deine Zusage abgelehnt — auch dann, wenn du sie im selben Moment abschickst wie jemand anderes.',
      'In der iOS-App kannst du dich bei einer vollen Party, auf die du antworten kannst, stattdessen auf die Warteliste setzen. Wird bis zum Beginn der Party ein Platz frei, rückt automatisch nach, wer am längsten wartet, und ist damit zugesagt. Wechselst du auf „vielleicht" oder „abgesagt", verlierst du deine Stelle. Einen Anspruch auf das Nachrücken gibt es nicht.',
      'Der Gastgeber kann dich jederzeit von seiner Gästeliste entfernen. Der Einladungslink funktioniert danach weiter, du könntest also erneut zusagen — ob das gewollt ist, klärt ihr unter euch, nicht über uns.',
      'Du kannst deine Antwort jederzeit über den runden Knopf in der Party ändern, bis sie vorbei ist, auch auf „abgesagt". Ganz von der Gästeliste nehmen kann dich nur der Gastgeber.',
      'Die Zeit, Zusagen und Absagen zu koordinieren, ersetzt keine Absprache: Ob eine Party stattfindet, wie sie abläuft und wer hineinkommt, entscheidet der Gastgeber, nicht die App.',
    ],
  },
  {
    heading: '8. Umfragen und Chat',
    paragraphs: [
      'Als Gastgeber kannst du deinen Gästen Fragen stellen — mit vorgegebenen Antwortmöglichkeiten, als Freitext oder beides.',
      'Antworten sind nicht anonym und nicht privat: Deine Auswahl und dein Freitext stehen mit deinem Namen daneben. Bei einer privaten Party sehen sie der Gastgeber und alle, die auf die Einladung geantwortet haben. Bei einer öffentlichen Party sieht sie jede angemeldete Person. Schreib in ein Freitextfeld nichts, was nicht alle diese Menschen lesen sollen.',
      'Als Gastgeber darfst du über eine Umfrage keine Angaben abfragen, die besonders geschützt sind — Gesundheit, Herkunft, Religion, politische Meinung, sexuelle Orientierung oder Ähnliches. Auch nicht scherzhaft, und auch nicht als Antwortmöglichkeit zum Anklicken.',
      'Jede Party, die eine Nutzerin oder ein Nutzer erstellt hat, hat in der iOS-App einen Chat. Schreiben und lesen können dort der Gastgeber und alle, die auf die Einladung geantwortet haben. Eine Nachricht hat bis zu 500 Zeichen; Bilder, Sprachnachrichten und Dateien gibt es nicht. Auf Nachrichten kannst du mit einem Emoji reagieren.',
      'Deine Nachrichten stehen mit deinem Namen und Bild im Chat und sind für alle darin sichtbar, auch für Gäste, die erst später dazukommen. Löschen kannst du nur deine eigenen Nachrichten; auch der Gastgeber kann fremde Nachrichten nicht löschen. Schreib nichts, was nicht alle Gäste dieser Party lesen sollen.',
      'Über die Glocke im Chat schaltest du ihn stumm. Dann bekommst du keine Mitteilungen mehr zu neuen Nachrichten in diesem Chat.',
      'Freunden kannst du in der iOS-App auch direkt schreiben. Für Direktnachrichten gelten dieselben Regeln wie für den Chat einer Party: bis zu 500 Zeichen, Reaktionen, nur eigene Nachrichten löschen, stummschalten über die Glocke. Schreiben kann nur, wer miteinander befreundet ist. Entfernt einer den anderen als Freund, bleibt der Verlauf lesbar, aber niemand kann mehr schreiben.',
    ],
  },
  {
    heading: '9. Die Daten der anderen Gäste',
    paragraphs: [
      'In einer Gästeliste siehst du die Namen, Bilder und Antworten anderer Menschen. Diese Angaben sind dir für diese eine Party anvertraut.',
      'In der iOS-App hat jede Person ein Profil mit Namen, Bild, drei Zahlen (Freunde, besuchte und gehostete Partys) und ihren kommenden Partys als Gastgeber. Du findest Profile über die Personensuche, über einen geteilten Link und überall, wo jemand mit einer Party verbunden ist. Über „Folgen" schickst du eine Freundschaftsanfrage; nimmt die Person an, seid ihr Freunde und seht gegenseitig eure Freunde und alle Partys, zu denen ihr zugesagt oder die ihr gehostet habt, auch öffentliche und vergangene. Was du so über deine Freunde erfährst, gilt wie eine Gästeliste: nur für dich, nicht zum Weitergeben. Freundschaften und Anfragen kannst du jederzeit entfernen. Mit dem Stern merkst du dir eine Party; das sieht niemand außer dir.',
      'Du darfst sie nicht kopieren, sammeln, veröffentlichen, an Dritte weitergeben oder für etwas anderes verwenden als für die Party, zu der sie gehören. Dasselbe gilt für die Adresse einer Party: Sie ist regelmäßig die Wohnung von jemandem und gehört weder in ein Chatprotokoll noch in ein soziales Netzwerk.',
      'Fotografierst oder filmst du auf einer Party, gelten die üblichen Regeln über Bildaufnahmen — die App ändert daran nichts.',
    ],
  },
  {
    heading: '10. Deine Inhalte',
    paragraphs: [
      'Titel, Beschreibungen, Adressen, Bilder und Umfragen, die du einstellst, bleiben deine Inhalte. Du räumst uns nur das Recht ein, sie im Rahmen der App zu speichern, technisch zu verarbeiten und den Personen anzuzeigen, die sie nach diesen Bedingungen sehen dürfen. Dieses Recht endet, wenn du den Inhalt oder dein Konto löschst.',
      'Ein Bild, das du hochlädst, verändern wir dabei: Es wird verkleinert, als JPEG neu gespeichert und von den Angaben der Kamera befreit — insbesondere von GPS-Koordinaten, Gerätemodell und Aufnahmezeitpunkt. Gespeichert wird nur diese bereinigte Fassung, nicht deine Originaldatei. Erlaubt sind Bilddateien bis 5 MB.',
      'Du sicherst zu, dass du die nötigen Rechte an dem hast, was du hochlädst. Lade keine Bilder hoch, an denen andere Rechte haben, und keine Fotos von Personen ohne deren Einverständnis.',
    ],
  },
  {
    heading: '11. Bilder sind über ihre Adresse abrufbar',
    paragraphs: [
      'Profilbilder und Party-Hintergründe liegen in einem öffentlichen Dateispeicher. Wer die Adresse einer solchen Datei kennt, kann das Bild abrufen, auch ohne Konto und ohne Einladung.',
      'Wir sagen das hier so deutlich, weil es der naheliegenden Erwartung widerspricht. Lade nichts hoch, was unter keinen Umständen nach außen geraten darf.',
      'Lädst du ein neues Bild hoch oder wechselst du zurück zu den Initialen, wird das alte gelöscht und seine Adresse ungültig. Was in dieser Zeit bereits kopiert wurde, können wir nicht zurückholen.',
    ],
  },
  {
    heading: '12. Was nicht erlaubt ist',
    paragraphs: [
      'Untersagt sind insbesondere: rechtswidrige, beleidigende, diskriminierende, gewaltverherrlichende oder jugendgefährdende Inhalte; Belästigung anderer Nutzerinnen und Nutzer; Werbung und gewerbliche Veranstaltungen; das Vortäuschen einer fremden Identität. Für solche Inhalte und für Menschen, die andere belästigen, ist in areuout kein Platz. Das gilt für Chat-Nachrichten genauso wie für Partys, Bilder und Umfragen.',
      'Der Chat und die Direktnachrichten lassen Nachrichten mit bestimmten Beleidigungen und Hassparolen gar nicht erst durch. Dass eine Nachricht durchgeht, heißt nicht, dass sie erlaubt ist.',
      'Ebenfalls untersagt sind automatisierte Zugriffe, das Durchprobieren von Einladungscodes, Versuche, die Zugriffsbeschränkungen der App zu umgehen, sowie das systematische Auslesen von Daten anderer Nutzerinnen und Nutzer.',
      'Nicht erlaubt ist außerdem, die App gewerblich zu nutzen, sie weiterzuverkaufen oder ihre Inhalte in einem anderen Dienst anzubieten.',
    ],
  },
  {
    heading: '13. Melden und Blockieren',
    paragraphs: [
      'In der App kannst du eine Party, eine Antwort auf eine Frage, eine Chat-Nachricht, eine Direktnachricht und eine Person melden: über „Party melden" im Menü der Party, über die Fahne neben einer Antwort, über langes Drücken auf eine Nachricht im Chat oder in einer Direktnachricht und dann „Melden" und über „Melden" im Profil der Person. Du wählst einen Grund — Spam, Belästigung, unangemessene Inhalte oder etwas anderes. Die gemeldete Person erfährt nicht, wer sie gemeldet hat. Wir sehen uns jede Meldung innerhalb von 24 Stunden an und gehen dann nach § 14 vor. Du kannst bis zu 20 Meldungen am Tag schicken.',
      'Über „Blockieren" im Profil einer Person oder nach langem Drücken auf eine ihrer Nachrichten im Chat blockierst du sie. Ihre Partys, Zusagen, Antworten und Chat-Nachrichten siehst du dann nicht mehr, und eure Direktnachrichten verschwinden für euch beide. Sie wird aus deinen kommenden Partys entfernt und kann dort weder zusagen noch anfragen; deine Zu- und Absagen zu ihren kommenden Partys werden gelöscht. Deine öffentlichen Partys kann sie weiterhin sehen. Wir benachrichtigen sie nicht. Unter „Profil → Einstellungen → Blockierte Personen" hebst du die Blockierung auf; was dabei gelöscht wurde, kommt nicht zurück.',
      'Fällt dir in areuout ein Inhalt auf, den du für rechtswidrig hältst, melde ihn uns per E-Mail an azzuro.kunz@gmail.com. Diese Adresse ist zugleich unsere Kontaktstelle nach den Artikeln 11 und 12 der Verordnung (EU) 2022/2065 (Digital Services Act) — für Nutzerinnen und Nutzer wie für Behörden. Die Kommunikationssprache ist Deutsch.',
      'Damit wir etwas tun können, brauchen wir: eine Begründung, warum du den Inhalt für rechtswidrig hältst; den Einladungslink oder eine andere Angabe, mit der wir den Inhalt finden; deinen Namen und deine E-Mail-Adresse (außer bei Meldungen zu Straftaten gegen die sexuelle Selbstbestimmung); und die Bestätigung, dass deine Angaben nach bestem Wissen zutreffen.',
      'Wir bestätigen den Eingang deiner Meldung, prüfen sie zügig und sorgfältig und teilen dir unsere Entscheidung mit, samt einer Begründung und dem Hinweis, wie du dagegen vorgehen kannst.',
      'Meldungen bearbeitet ein Mensch — areuout ist ein privates Projekt. Außer dem Wortfilter im Chat (§ 12) gibt es keine automatisierte Inhaltsprüfung. Wir durchsuchen die App auch nicht von uns aus nach Verstößen; wir werden tätig, wenn wir Kenntnis erlangen.',
    ],
  },
  {
    heading: '14. Was wir bei Verstößen tun',
    paragraphs: [
      'Verstößt ein Inhalt gegen diese Bedingungen oder gegen geltendes Recht, können wir ihn entfernen oder unsichtbar machen — eine einzelne Party, ein Bild, eine Umfrage, eine Chat-Nachricht oder einen Namen. Bei erheblichen oder wiederholten Verstößen können wir zusätzlich das Konto sperren oder löschen.',
      'Wir wählen dabei das mildeste Mittel, das ausreicht, und weisen dich vorher auf den Verstoß hin, soweit das möglich und zumutbar ist.',
      'Entfernen wir etwas oder sperren wir dein Konto, sagen wir dir, was wir getan haben und warum, auf welche Grundlage wir uns stützen und ob eine Meldung dahinterstand.',
      'Du kannst unserer Entscheidung widersprechen: formlos per E-Mail an die Adresse aus § 13, innerhalb von sechs Monaten. Wir sehen sie uns dann noch einmal an. Der Weg zu Gerichten und Behörden steht dir unabhängig davon offen.',
    ],
  },
  {
    heading: '15. Unsere eigenen Inhalte',
    paragraphs: [
      'Die App selbst, ihr Aufbau, ihre Texte und die vorgegebenen Hintergrundmotive, aus denen du beim Erstellen einer Party wählen kannst, gehören uns oder unseren Lizenzgebern.',
      'Du darfst sie innerhalb der App nutzen — mehr Rechte räumen wir dir daran nicht ein. Insbesondere darfst du die Hintergrundmotive nicht herunterladen und außerhalb von areuout verwenden.',
    ],
  },
  {
    heading: '16. E-Mails von uns',
    paragraphs: [
      'Wir schicken dir E-Mails, die zum Betrieb deines Kontos gehören: den Bestätigungscode bei der Anmeldung und die Nachricht zum Zurücksetzen deines Passworts.',
      'Werbung verschicken wir nicht. Diese Servicenachrichten lassen sich nicht einzeln abbestellen — sie gehören zur Nutzung. Willst du sie nicht mehr bekommen, kannst du dein Konto löschen.',
    ],
  },
  {
    heading: '17. Verfügbarkeit, Änderungen und keine Datensicherung',
    paragraphs: [
      'areuout ist ein kostenloses Angebot in einer frühen Fassung. Es besteht kein Anspruch auf eine bestimmte Verfügbarkeit, auf bestimmte Funktionen oder darauf, dass Funktionen erhalten bleiben. Wartungsarbeiten, Störungen und Weiterentwicklungen können den Dienst zeitweise unterbrechen oder verändern.',
      'Wir führen keine Sicherungskopien deiner Daten, aus denen sich etwas wiederherstellen ließe. Was gelöscht wird — von dir, vom Gastgeber deiner Party oder durch einen technischen Fehler —, ist weg. Nutze areuout deshalb nicht als einzigen Ort, an dem etwas steht, das du behalten willst.',
      'Wir können den Dienst auch ganz einstellen. Das ist ein privates Projekt, kein Unternehmen. Ist es absehbar, kündigen wir es vorher in der App an, mit angemessenem Vorlauf; danach werden die gespeicherten Daten gelöscht.',
    ],
  },
  {
    heading: '18. Beendigung',
    paragraphs: [
      'Du kannst dein Konto jederzeit ohne Angabe von Gründen unter „Profil → Einstellungen → Account verwalten" löschen. Das geschieht sofort und ist nicht rückgängig zu machen.',
      'Gelöscht werden dabei dein Profil, deine Freundschaften, deine gemerkten Partys, deine Bilder, deine Antworten auf fremde Einladungen, deine Chat-Nachrichten in allen Chats, deine Direktnachrichten samt der ganzen Gespräche — und alle Partys, die du erstellt hast, samt deren Zusagen, Umfragen, Antworten und Chat. Deine Gäste verlieren diese Partys damit ebenfalls, und ihre Einladungslinks führen ins Leere. Sag ihnen vorher Bescheid, wenn eine Party noch bevorsteht.',
      'Wir können ein Konto nach § 14 sperren oder löschen. Außerdem können wir den Nutzungsvertrag mit einer Frist von 14 Tagen ordentlich kündigen; die Kündigung geht an die E-Mail-Adresse deines Kontos.',
    ],
  },
  {
    heading: '19. Haftung',
    paragraphs: [
      'Wir haften unbeschränkt für Vorsatz und grobe Fahrlässigkeit sowie für Schäden aus der Verletzung des Lebens, des Körpers oder der Gesundheit.',
      'Bei einfacher Fahrlässigkeit haften wir nur bei Verletzung einer wesentlichen Vertragspflicht — also einer Pflicht, deren Erfüllung die ordnungsgemäße Nutzung überhaupt erst ermöglicht und auf deren Einhaltung du vertrauen darfst — und begrenzt auf den vertragstypischen, vorhersehbaren Schaden.',
      'Für Schäden im Zusammenhang mit einer Party selbst haften wir nicht; dafür ist der Gastgeber verantwortlich. Ebenso wenig haften wir für Inhalte, die Nutzerinnen und Nutzer einstellen, und für den Verlust von Daten, die du entgegen § 17 nur hier gespeichert hast.',
      'Die Haftung nach dem Produkthaftungsgesetz bleibt unberührt.',
    ],
  },
  {
    heading: '20. Freistellung',
    paragraphs: [
      'Verletzt du mit deinen Inhalten oder mit deiner Nutzung der App die Rechte Dritter, stellst du uns von deren Ansprüchen frei — einschließlich der Kosten einer angemessenen Rechtsverteidigung.',
      'Das gilt nicht, soweit du die Verletzung nicht zu vertreten hast. Wir informieren dich, sobald jemand solche Ansprüche gegen uns erhebt.',
    ],
  },
  {
    heading: '21. Datenschutz',
    paragraphs: [
      'Welche Daten wir verarbeiten, wozu, wer sie zu sehen bekommt und welche Rechte du hast, steht in der Datenschutzerklärung. Sie ist Teil der Antwort auf jede Frage nach deinen Daten und geht diesen Bedingungen dort vor, wo es um die Verarbeitung geht.',
    ],
  },
  {
    heading: '22. Änderungen dieser Bedingungen',
    paragraphs: [
      'Wir können diese Bedingungen ändern, wenn sich die App oder die Rechtslage ändert. Über wesentliche Änderungen informieren wir dich in der App, bevor sie wirksam werden.',
      'Bist du nicht einverstanden, kannst du dein Konto löschen. Nutzt du die App nach dem Hinweis weiter, gelten die geänderten Bedingungen.',
    ],
  },
  {
    heading: '23. Schlussbestimmungen',
    paragraphs: [
      'Es gilt deutsches Recht. Ist eine Bestimmung dieser Bedingungen unwirksam, bleibt der übrige Teil davon unberührt.',
      'Verbraucherinnen und Verbraucher können sich unabhängig davon stets auf die zwingenden Vorschriften ihres Aufenthaltsstaats berufen.',
    ],
  },
]

export const NUTZUNGSBEDINGUNGEN: LegalDocument = {
  title: 'Nutzungsbedingungen',
  updated: '7. Dezember 2026',
  sections: SECTIONS,
}
