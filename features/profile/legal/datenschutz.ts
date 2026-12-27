import type { LegalDocument, LegalSection } from './types'

// Diese Erklärung beschreibt, was der Code tatsächlich tut — nicht was ein Generator-
// Baukasten vermutet. Sie folgt der Gliederung, die Art. 13 DSGVO verlangt, und füllt
// jeden Punkt mit dem, was am 26.08.2026 im Quelltext, in der Live-Datenbank und in den
// Antworten der beteiligten Server nachgeprüft wurde.
//
// Belegstellen für jeden genannten Empfänger:
//
// Seit 2026-12-08 gibt es keine Web-App mehr, nur die iOS-App (ab 2.0 nativ). Die Website
// www.areuout.com liefert Startseite, „Über uns“, Kontakt (Formular über Resend, siehe
// app/api/kontakt), Rechtstexte, Link-Seiten, Bilder und den Passwort-Reset. OpenFreeMap und Photon nutzte nur die Web-App samt iOS-Hülle bis 1.x;
// sie sind deshalb aus dem Text entfernt.
//
//   Supabase        native/areuout/Supabase.swift, lib/supabase/* (Website: Reset, Vorschau)
//   Cloudflare      nirgends im Code — Supabase setzt es selbst vor seine API. Belegt über
//                   die Antwort-Header: server: cloudflare auf /rest/v1/ UND /storage/v1/
//   Vercel          Hosting — von Arthur am 26.08.2026 bestätigt, vorbereitet über lib/site.ts
//   Resend          Mailversand. Noch NICHT angeschlossen: bis zur Umstellung verschickt
//                   Supabase Auth die Mails selbst. Steht auf Arthurs ausdrückliche
//                   Entscheidung trotzdem schon hier, damit der Text beim Umstellen nicht
//                   nachgezogen werden muss — deshalb nennt Abschnitt 7 beide Wege in
//                   einem Satz, statt heute etwas Falsches zu behaupten. Betreiber ist
//                   Plus Five Five, Inc., San Francisco; DPF-zertifiziert nach eigener
//                   DPA, Abschnitt 11.1, zusätzlich Standardvertragsklauseln.
//                   Seit 15.10.2026 angeschlossen für die Meldungs-Benachrichtigung an
//                   Arthur: supabase/functions/report-email/index.ts, aufgerufen vom
//                   Trigger reports_email_new. Inhalt nur id, kind, reason, created_at.
//                   Die Auth-Mails laufen weiter über Supabase
//   Route anzeigen  native/areuout/Detail — Apple Karten oder Google Maps, erst beim Antippen
//   Website öffnen  native/areuout/Detail — öffnet Safari, erst beim Antippen; nichts über
//                   die Person geht mit
//   Anthropic       supabase/functions/party-agent/claude.ts (Party-Agent). Bekommt nur
//                   öffentliche Webseiten und die gespeicherten Event-Angaben, nie Daten von
//                   Nutzerinnen und Nutzern
//   Google Sign-In  native/areuout/Auth/AuthService.swift
//
// Drei Messungen, die im Text auftauchen und deshalb hier festgehalten sind (Messung 2
// gehört zur Google-Kartenvorschau, die mit dem Redesign entfallen ist, und steht nur
// noch zur Geschichte hier):
//
//   1. Serverstandort. db.<ref>.supabase.co löst auf 2a05:d014:128e:9500:… auf; AWS führt
//      2a05:d014::/35 in ip-ranges.json unter eu-central-1 — Frankfurt am Main. Die
//      API-Domain hilft nicht weiter, sie zeigt auf Cloudflare-IPs.
//   2. Die Kartenvorschau setzt kein Cookie. Ein HEAD auf die Static-Maps-URL mit unserem
//      Key antwortet mit 200, content-type: image/png und KEINEM Set-Cookie-Header. Das
//      ist der Grund, warum § 25 Abs. 1 TDDDG hier nicht greift und Art. 6 Abs. 1 lit. f
//      die tragende Grundlage ist: es wird nichts auf dem Gerät gespeichert oder gelesen.
//   3. Photon läuft auf 116.202.51.114 — laut RIPE Hetzner Online GmbH, Deutschland. Also
//      kein Drittland, obwohl die Anfrage das Gerät verlässt.
//
// Was hier bewusst NICHT mehr steht: die frühere Zusage, die Adresse eines hochgeladenen
// Bildes lasse sich „weder erraten noch auflisten". Der Pfad ist {user_id}/avatar-{ms}.jpg
// beziehungsweise {user_id}/{party_id}/background.jpg — er enthält keine zufällige
// Komponente. Ein Versprechen, das die Policies nicht halten, gehört nicht in eine
// Datenschutzerklärung. Der Text sagt deshalb nur das, was zutrifft: der Speicher ist
// öffentlich, wer die Adresse hat, kommt an das Bild.
//
// Zum Auflisten stand hier bis zum 27.08.2026, die SELECT-Policy beider Buckets sei
// `authenticated` ohne weitere Einschränkung — jeder angemeldete Account konnte also
// fremde Bilder auflisten. Das ist seit Migration 20260827100812 nicht mehr so: die
// Policies gelten nur noch für den eigenen Ordner. Am Satz im Text ändert das nichts,
// denn die Buckets bleiben öffentlich; geschlossen ist das Auflisten, nicht die URL.
//
// Nachtrag 27.08.2026: Der Satz in Abschnitt 6, nach dem die Anschrift nach der Party
// nicht mehr im Link steht, wird seither auch vom Server gehalten, nicht nur von der
// Oberfläche — get_party_by_invite_code liefert location dann leer aus (Migration
// 20260827113025). Ausgenommen ist der Gastgeber, der seine eigene vergangene Party
// weiterhin vollständig sieht.
//
// Nachtrag 11.10.2026: an das Redesign angepasst. Abschnitt 6 beschreibt jetzt Explore
// (get_explore_parties: alle Partys bis 24 h nach dem Ende, private mit verwischtem
// Punkt), die Gästeliste ohne Zugangsprüfung (get_party_guest_list, auch bei privaten
// Partys — bewusst so gelassen), die Umfragen (get_party_poll_data: öffentlich jeder
// Angemeldete, privat nur Mitglieder), die Adresse (has_exact_access plus
// party_visible_until) und die Anfragen (join_requests, nur der Host liest sie).
// invite_opens und join_requests hängen per ON DELETE CASCADE an Konto und Party, also
// bleibt Abschnitt 11 wahr. Google Maps ist durch OpenFreeMap ersetzt.
//
// Nachtrag 15.10.2026: Melden und Blockieren (Store-Schritt 13b, SCHEMA.md 9c).
// reports: Melder, Gemeldeter, Party (bei einer Person leer), Art, Grund, Status, bei
// einer Antwort ihr Wortlaut zum Zeitpunkt der Meldung, Zeitpunkt. RLS ohne jede Policy
// und ohne Rechte für anon und authenticated: lesen kann nur Arthur über Dashboard oder
// MCP. blocks: Blockierender, Blockierter, Zeitpunkt; nur der Blockierende liest seine
// Zeilen. Alle Fremdschlüssel beider Tabellen kaskadieren von profiles, reports auch von
// events — Abschnitt 11 stimmt also. Die Gründe sind fest, Freitext gibt es nicht.
//
// Nachtrag 15.10.2026 (Benachrichtigung): jede neue Meldung schickt Arthur eine Mail über
// Resend an azzuro.kunz@gmail.com (Postfach bei Google Mail). Sie enthält nur id, kind,
// reason und created_at, keine Namen, keine Nutzer-IDs, keine Party und keinen Wortlaut.
// Die Meldungs-ID ist trotzdem ein pseudonymes Datum (Art. 4 Nr. 5 DSGVO): Arthur kann sie
// in der Datenbank auflösen. Deshalb steht die Benachrichtigung in Abschnitt 7, obwohl
// weder Resend noch Google aus ihr eine Person ablesen können. Abschnitt 8 (Resend in den
// USA) gilt unverändert.
//
// Nachtrag 02.11.2026 (Launch Plan, Sitzung 3), nachgeprüft im Code und lesend in der
// Live-Datenbank: Sign in with Apple nur in der iOS-App (isNativeLogin), Apple liefert sub
// und E-Mail, beim ersten Mal den Namen (user_metadata given_name/family_name). Google legt
// sub, email, name, full_name, picture und avatar_url ab, im Browser wie nativ. auth.sessions
// hält ip und user_agent, kaskadiert von auth.users; eine Frist darüber hinaus ist nicht
// belegt. private.invite_lookup_misses hält client_ip nur bei Fehlversuchen und wird nur
// zufällig (1 zu 100) um Zeilen älter als eine Stunde bereinigt. Der Trigger
// users_keep_while_files_remain verweigert das Löschen, solange avatars/{uid}/ oder
// event-backgrounds/{uid}/ Dateien enthält. push_tokens: tote Tokens werden NICHT gelöscht
// (send-push), deshalb verspricht der Text das nicht. Region eu-central-1 per get_project.
// Mails zu Partys verschickt niemand mehr, Mitteilungen ersetzen sie.
//
// Nachtrag 28.11.2026, nachgeprüft lesend in der Live-Datenbank: get_party_guest_list (und
// get_party_guests, get_event_attendees*) prüft private.may_see_guest_list — bei einer
// öffentlichen Party nur der Host (Migration 20261128195135). Warteliste (Migration
// 20261128202656): rsvps.status 'waitlisted' mit rsvps.waitlisted_at, Nachrücken per
// private.promote_waitlist mit Push. Die Pushes nennt Abschnitt 4 jetzt vollständig:
// Anfrage (push_new_join_request), angenommen/abgelehnt, Änderung und Absage
// (push_party_changes, push_party_cancelled: going, maybe, waitlisted), Erinnerung 48 h vorher
// (send_party_reminders: maybe und geöffneter Link ohne Antwort), Nachrücken.
//
// Nachtrag 03.12.2026: Kategorie (events.category, category_other, Migration 20261120091233)
// in Abschnitt 4 und 6 ergänzt.
// Die native iOS-App sucht Adressen mit MKLocalSearchCompleter/MKLocalSearch (Apple), nicht
// mit Photon (native/areuout/Create/FormSheets.swift), und zeigt Apple-Karten (MapKit,
// native/areuout/Explore/ExploreView.swift) statt OpenFreeMap.
// Nachtrag 05.12.2026: Mindestalter einer Party (events.min_age, Migration 20261205145539)
// in Abschnitt 4 und 6 ergänzt. Nur ein Hinweis des Hosts, kein Alter der Nutzer.
// Nachtrag 07.12.2026: Direktnachrichten (Direct Messages Plan, SCHEMA.md 9n,
// 20261207223910_add_direct_messages): dm_threads (Paar), dm_messages (Absender, Text bis 500,
// Zeitpunkt), dm_reactions, dm_state (gelesen, stumm, letzte Mitteilung). Nur Freunde schreiben;
// entfreundet nur lesen; blockiert für beide weg. Konto gelöscht: Gespräch kaskadiert ganz, auch
// die Nachrichten des Gegenübers. Mitteilung „Neue Nachricht“, Titel „areuout“, data thread_id.
// Melden: reports.kind 'dm', dm_message_id, message_text. Wortfilter wie im Party-Chat.
//
// Nachtrag 06.12.2026: Chat einer Party (Chat Plan, SCHEMA.md 9j bis 9l), nur in der iOS-App.
// chat_messages (Absender, Party, Text bis 500 Zeichen, Zeitpunkt), chat_reactions (wer, welches
// Emoji), chat_state (zuletzt gelesen, stumm, letzte Chat-Mitteilung). Zugang
// private.may_use_chat: Host und jede Person mit einer Antwort (auch abgesagt), nie bei Events
// des Party-Agenten. Reaktionen zeigt die App nur als Zahl (reaction_counts), nie mit Namen. Alle Fremdschlüssel
// kaskadieren von profiles und events. Mitteilung „Neue Nachricht im Chat" (push_chat_message),
// höchstens eine bis zum nächsten Lesen. Wortfilter private.has_blocked_word, feste Liste.
// Meldungen einer Nachricht behalten ihren Wortlaut (reports.message_text), auch wenn die
// Nachricht gelöscht wird; die Mail an Arthur enthält ihn nicht.
// Nachtrag 07.12.2026: Profil-Redesign (SCHEMA.md 9m), nur in der iOS-App. friendships
// (wer fragt, wer gefragt wird, offen/angenommen, Zeitpunkte), saved_parties (wer, welche
// Party, wann). Profile (get_profile): Name, Bild und drei Zähler für jede angemeldete Person;
// kommende gehostete Partys für jede; Freunde, alle besuchten (nur zugesagt) und alle gehosteten
// Partys nur für die Person selbst und ihre Freunde — auch öffentliche Partys (Arthur,
// 2026-12-07). Personensuche search_people: Name, ab 2 Zeichen, höchstens 20 Treffer. Blockieren
// löscht die Freundschaft. Alles kaskadiert von profiles und events.
// Nachtrag 2026-12-07 (20261207222242_push_friend_requests): Mitteilung bei neuer
// Freundschaftsanfrage (an die gefragte Person, höchstens eine pro Person und 24 h,
// private.friend_request_pushes) und bei angenommener Anfrage (an die fragende Person, mit der
// Kennung des neuen Freundes). Titel fest „areuout“, kein Name. Ablehnen pusht nicht.
// Nachtrag 2026-12-25 (20261227162611_push_new_party_to_friends): Mitteilung an Freunde bei
// einer neuen Party, als einzige mit Vornamen, höchstens eine pro Gastgeber und 24 h
// (private.new_party_pushes).
// Nachtrag 2026-12-27 (20261227162613_push_the_host_about_answers): Mitteilungen an den Host
// über neue Zusagen (gebündelt) und lange offene Anfragen, ohne Namen
// (private.host_answer_pushes, private.host_request_reminders).
//
// Kein Analytics, kein Tracking, keine Werbe-Cookies — im ganzen Projekt kein einziger
// Treffer. Deshalb braucht die App auch kein Cookie-Banner: die einzigen Cookies sind die
// Auth-Cookies von Supabase, und die sind technisch notwendig (§ 25 Abs. 2 Nr. 2 TDDDG).
const SECTIONS: LegalSection[] = [
  {
    paragraphs: [
      'Diese Erklärung sagt dir, welche Daten areuout über dich verarbeitet, warum, wer sie zu sehen bekommt und was du dagegen tun kannst.',
      'Sie beschreibt die App, nicht den Standardtext eines Generators: Jeder hier genannte Dienst steht auch wirklich im Quelltext — und jeder, der dort steht, ist hier genannt.',
    ],
  },
  {
    heading: '1. Das Wichtigste in Kürze',
    paragraphs: [
      'areuout ist ein privates Projekt, kein Unternehmen. Es gibt keine Werbung, kein Tracking, keine Auswertung deines Verhaltens und keinen Verkauf von Daten.',
      'Gespeichert wird, was die App braucht: dein Konto, deinen Namen, deine Partys, deine Antworten auf Einladungen, deine Anfragen an private Partys, deine Nachrichten und Reaktionen im Chat einer Party und in Direktnachrichten, deine Freunde und Freundschaftsanfragen, die Partys, die du dir merkst, deine Meldungen, wen du blockiert hast, das Token deines Geräts, wenn du in der iOS-App Mitteilungen erlaubst, und zu jeder Sitzung, in der du angemeldet bist, IP-Adresse und Gerätekennung. Kein Geburtsdatum, kein Alter, kein Geschlecht, keine Telefonnummer, keine Wohnanschrift, kein Gerätestandort.',
      'Die Datenbank steht in Frankfurt am Main. Nach außen gehen Daten nur an die wenigen Dienstleister, die in Abschnitt 7 einzeln aufgezählt sind.',
      'Du kannst dein Konto jederzeit in der App löschen. Deine Daten verschwinden dann sofort und vollständig, nicht erst nach einer Frist.',
      'areuout gibt es als App für das iPhone. Die Website www.areuout.com zeigt nur Informationen, diese Rechtstexte und die Seiten hinter geteilten Links; anmelden kannst du dich dort nicht. Sie setzt keine Cookies, außer kurz beim Zurücksetzen deines Passworts. Deshalb fragt dich auch kein Banner um Erlaubnis.',
    ],
  },
  {
    heading: '2. Wer verantwortlich ist',
    paragraphs: [
      'Arthur Kunz, Bretschneiderstraße 14, 04229 Leipzig, Deutschland.',
      'E-Mail: azzuro.kunz@gmail.com. Telefon: +49 173 3530620.',
      'Verantwortlicher im Sinne von Art. 4 Nr. 7 DSGVO ist, wer über Zwecke und Mittel der Verarbeitung entscheidet. Das ist hier eine Privatperson, kein Unternehmen — an der Verantwortung ändert das nichts.',
      'Ein Datenschutzbeauftragter ist nicht bestellt. Die Voraussetzungen nach Art. 37 DSGVO und § 38 BDSG liegen nicht vor: Die App wird nicht von zwanzig Personen betrieben, verarbeitet keine besonderen Datenkategorien und überwacht niemanden systematisch.',
    ],
  },
  {
    heading: '3. Mindestalter',
    paragraphs: [
      'areuout richtet sich an Menschen ab 16 Jahren. Mit der Anmeldung bestätigst du, dass du mindestens 16 Jahre alt bist.',
      'Wir speichern bewusst kein Geburtsdatum und kein Alter. Die Altersgrenze steht in den Nutzungsbedingungen, nicht in einem Datenfeld — so wird für die Alterskontrolle kein zusätzliches Datum erhoben. Das bedeutet zugleich: Wir können dein Alter nicht selbst prüfen und verlassen uns auf deine Angabe.',
      'Erfahren wir, dass ein Konto einer jüngeren Person gehört, löschen wir es.',
    ],
  },
  {
    heading: '4. Welche Daten verarbeitet werden',
    paragraphs: [
      'Konto: deine E-Mail-Adresse, dein Passwort, der Zeitpunkt der Anmeldung und der letzten Anmeldung sowie die Information, ob deine E-Mail-Adresse bestätigt ist und ob du dich per E-Mail, über Google oder Apple anmeldest. Das Passwort wird ausschließlich als kryptografischer Hash gespeichert, niemals im Klartext — auch wir können es nicht lesen.',
      'Profil: Vorname, Nachname, eine Avatar-Farbe und, wenn du eines hochlädst, ein Profilbild.',
      'Partys, die du erstellst: Titel, die Kategorie, sofern angegeben (bei „Sonstiges" mit einem frei eingegebenen Text), Beschreibung, Motto, Dresscode, Beginn mit Datum und Uhrzeit, ein optionales Ende, das auch an einem späteren Tag liegen kann, Adresse samt Kartenposition, ob die Party öffentlich oder privat ist, optionale maximale Gästezahl, ein optionaler Preis, ein optionales Mindestalter (16, 18 oder 21 Jahre, nur als Hinweis für deine Gäste), ein optionaler Link zu einer Website, ein optionaler Veranstalter (frei eingegebener Text, zum Beispiel der Name eines Clubs oder einer Person), ein Hintergrundbild — entweder eines der vorgegebenen Motive oder ein eigenes Foto — sowie ein zufällig erzeugter Einladungscode und der Erstellzeitpunkt.',
      'Teilnahme: deine Antwort auf eine Einladung (zugesagt, vielleicht, abgesagt oder, bei einer vollen Party, Warteliste) und der Zeitpunkt, zu dem du sie gegeben hast; stehst du auf einer Warteliste, auch seit wann, denn danach richtet sich deine Stelle. Öffnest du angemeldet einen Einladungslink, wird gespeichert, dass du ihn geöffnet hast, bis der Gastgeber den Link zurücksetzt oder dich von der Gästeliste entfernt. Damit wird dir die Adresse angezeigt. Fragst du bei einer privaten Party an, speichern wir die Anfrage und ihren Zeitpunkt, bis der Gastgeber sie annimmt oder ablehnt, die Party gelöscht wird oder du dein Konto löschst — auch über das Ende der Party hinaus.',
      'Umfragen: die Fragen und Antwortmöglichkeiten, die ein Gastgeber stellt, und deine Auswahl beziehungsweise dein Freitext dazu.',
      'Freunde: In der iOS-App kannst du anderen folgen. Dann speichern wir, wer wen angefragt hat, ob die Anfrage noch offen oder angenommen ist und die Zeitpunkte dazu. Freunde seid ihr erst, wenn die andere Person annimmt.',
      'Gemerkte Partys: Merkst du dir in der iOS-App eine Party mit dem Stern, speichern wir, welche Party du dir gemerkt hast und wann. Das sieht niemand außer dir.',
      'Chat: Partys, die Nutzerinnen und Nutzer erstellt haben, haben in der iOS-App einen Chat. Schreibst du dort, speichern wir deine Nachricht (bis 500 Zeichen), die Party und den Zeitpunkt. Reagierst du mit einem Emoji, speichern wir, welches Emoji du an welche Nachricht gesetzt hast. Außerdem speichern wir für jeden Chat, bis wann du ihn gelesen hast, ob du ihn stummgeschaltet hast und wann du zuletzt eine Mitteilung dazu bekommen hast. Bilder, Sprachnachrichten oder Dateien lassen sich im Chat nicht verschicken.',
      'Direktnachrichten: In der iOS-App kannst du Freunden direkt schreiben. Dafür speichern wir das Gespräch zwischen euch beiden, jede Nachricht (bis 500 Zeichen) mit Absender und Zeitpunkt, eure Reaktionen und für jede von euch beiden, bis wann sie das Gespräch gelesen hat, ob sie es stummgeschaltet hat und wann sie zuletzt eine Mitteilung dazu bekommen hat. Bilder, Sprachnachrichten oder Dateien lassen sich nicht verschicken.',
      'Meldungen und Blockierungen: Meldest du eine Party, eine Antwort, eine Chat-Nachricht, eine Direktnachricht oder eine Person, speichern wir, wer wen gemeldet hat, die Party, den gewählten Grund, den Zeitpunkt, ob die Meldung erledigt ist, und bei einer Antwort, Chat-Nachricht oder Direktnachricht ihren Wortlaut zum Zeitpunkt der Meldung. Dieser Wortlaut bleibt in der Meldung, auch wenn die Nachricht danach gelöscht wird. Blockierst du jemanden, speichern wir, wen du blockiert hast, und seit wann.',
      'Mitteilungen: Erlaubst du in der iOS-App Mitteilungen, speichern wir das Token, über das Apple dein Gerät erreicht, zusammen mit deinem Konto und den Zeitpunkten, zu denen es eingetragen und zuletzt bestätigt wurde. Darüber erfährst du, wenn jemand bei deiner Party anfragt oder zusagt (Zusagen gesammelt, höchstens eine Mitteilung pro Stunde und Party), wenn eine Anfrage bei deiner Party länger auf deine Antwort wartet, wenn deine Anfrage angenommen oder abgelehnt wurde, wenn sich Datum, Uhrzeit, Ende oder Ort einer Party ändern, auf die du geantwortet hast, wenn sie abgesagt wird, wenn du von einer Warteliste nachrückst, 48 Stunden vor einer Party, wenn du mit „vielleicht" geantwortet oder ihren Einladungslink geöffnet, aber noch nicht geantwortet hast, wenn im Chat einer Party eine neue Nachricht steht — höchstens eine solche Mitteilung, bis du den Chat wieder geöffnet hast, und keine, wenn du ihn stummgeschaltet hast —, wenn dir ein Freund eine Direktnachricht schreibt (höchstens eine Mitteilung, bis du das Gespräch wieder geöffnet hast, und keine, wenn du es stummgeschaltet hast), wenn dir jemand eine Freundschaftsanfrage schickt (von derselben Person höchstens eine Mitteilung pro Tag), wenn jemand deine Freundschaftsanfrage annimmt und wenn ein Freund eine Party erstellt (von derselben Person höchstens eine Mitteilung pro Tag). Auf dem Sperrbildschirm stehen dabei nur der Titel der Party (bei Freundschaftsanfragen und Direktnachrichten „areuout“) und ein fester Satz, nie der Text einer Nachricht. Den Namen einer Person nennt nur die Mitteilung über eine neue Party: Erstellst du eine Party, auch eine private, sehen deine Freunde dort deinen Vornamen und den Titel, nicht die Adresse. Damit wir dieselbe Person nicht mehrmals am Tag anfragen lassen, speichern wir, wann zuletzt eine Mitteilung über eine Anfrage von ihr an dich ging, und bei neuen Partys, wann zuletzt eine Mitteilung an die Freunde des Gastgebers ging. Damit der Gastgeber jede Zusage nur einmal gemeldet bekommt, speichern wir zu jeder Zusage, wann sie ihm gemeldet wurde, und zu jeder Party, wann er zuletzt an offene Anfragen erinnert wurde. Diese Angaben werden mit der Party gelöscht, die zu einer Zusage auch mit dem Konto der Person, die zugesagt hat. Das Token wird gelöscht, wenn du dich auf dem Gerät abmeldest, solange Mitteilungen dort erlaubt sind, wenn sich auf demselben Gerät jemand anderes anmeldet, wenn du mehr als zehn Geräte eingetragen hast (dann das älteste) und mit deinem Konto.',
      'Technische Verbindungsdaten: Beim Aufruf der App und bei jeder Datenbankabfrage fallen bei unseren Dienstleistern IP-Adresse, Browser- und Gerätekennung, Zeitpunkt, Herkunftsland und die aufgerufene Adresse an. In unserer eigenen Datenbank landen davon zwei Dinge. Zu jeder Sitzung, in der du angemeldet bist, speichert der Kontodienst von Supabase die IP-Adresse und die Browser- beziehungsweise Gerätekennung; diese Angaben werden mit deinem Konto gelöscht. Und öffnet jemand einen Einladungslink mit einem Code, den es nicht gibt, speichern wir seine IP-Adresse mit der Zahl der Fehlversuche, damit sich Codes nicht durchprobieren lassen. Diese Einträge werden frühestens nach einer Stunde gelöscht; eine feste Frist gibt es dafür nicht.',
      'Bilder: Aus jedem Bild, das du hochlädst, werden vor dem Speichern die Kameradaten entfernt. Das betrifft insbesondere GPS-Koordinaten, Gerätemodell und Aufnahmezeitpunkt, die Handykameras in ihre Fotos schreiben. Gespeichert wird nur eine verkleinerte Fassung ohne diese Angaben.',
      'Umschauen ohne Konto: Öffentliche Partys, die areuout selbst einträgt, siehst du in der App auch ohne Konto. Dabei fallen nur die technischen Verbindungsdaten von oben an.',
      'Zählungen: Wir zählen pro Tag, wie oft die App ohne Konto geöffnet, eine Party angesehen, die Anmeldung gezeigt oder etwas geteilt wird. Gespeichert wird nur die Zahl, ohne Kennung, ohne IP-Adresse und ohne Verbindung zu dir; auf deinem Gerät wird dafür nichts gespeichert oder ausgelesen. Außerdem sehen wir pro Woche in Summe, wie viele neue Konten danach eine Party zugesagt oder gemerkt haben und wiedergekommen sind. Grundlage ist Art. 6 Abs. 1 lit. f DSGVO: Wir wollen wissen, ob die App nützt.',
      'Mitteilungen ohne unseren Server: Hast du Mitteilungen erlaubt, erinnert dich die App donnerstags an die Partys am Wochenende und am Partytag an Partys, denen du zugesagt oder die du dir gemerkt hast. Beides plant sie nur auf deinem iPhone. Die Mitteilung am Donnerstag kannst du in den Einstellungen der App ausschalten. Auch der Filter „Unter 18“ bleibt nur auf deinem Gerät; wir erfahren nicht, ob du ihn nutzt.',
      'Kontaktformular: Schreibst du uns über das Formular auf der Website, verarbeiten wir das gewählte Thema, deinen Namen, deine E-Mail-Adresse, deine Nachricht und, wenn du ihn angibst, den Namen deines Clubs. Die Website selbst speichert davon nichts: Die Nachricht geht als E-Mail über Resend an unser Postfach (Abschnitt 7) und liegt dann dort.',
      'Nicht erhoben werden: Geburtsdatum, Alter, Geschlecht, Telefonnummer, deine eigene Wohnanschrift und der Standort deines Geräts. Die App fragt nichts davon ab und hat für nichts davon ein Feld.',
    ],
  },
  {
    heading: '5. Wozu, und auf welcher Rechtsgrundlage',
    paragraphs: [
      'Konto, Profil, Partys, Einladungen, Zusagen, Anfragen, Umfragen, den Chat, Direktnachrichten, Freunde und gemerkte Partys verarbeiten wir, um dir die App bereitzustellen — Art. 6 Abs. 1 lit. b DSGVO, Erfüllung des Nutzungsvertrags. Ohne diese Daten gibt es kein Konto und keine Party. Du bist zu keiner Angabe gesetzlich verpflichtet; ohne sie lässt sich die App aber nicht nutzen.',
      'Meldest du dich über Google oder, in der iOS-App, über Apple an, beruht auch das auf Art. 6 Abs. 1 lit. b DSGVO: Ohne eine E-Mail-Adresse, die dein Konto identifiziert, kommt kein Nutzungsvertrag zustande. Welchen Weg du nimmst, entscheidest du — wählst du E-Mail und Passwort, findet die Verarbeitung über Google oder Apple nicht statt.',
      'Ein Profil- oder Hintergrundbild hochzuladen ist freiwillig und beruht auf deiner Einwilligung nach Art. 6 Abs. 1 lit. a DSGVO. Du kannst sie jederzeit widerrufen, indem du das Bild entfernst; die Verarbeitung bis dahin bleibt rechtmäßig.',
      'E-Mails, die die App dir schickt — der Bestätigungscode bei der Anmeldung und das Zurücksetzen des Passworts —, sind Teil dieser Bereitstellung und beruhen ebenfalls auf Art. 6 Abs. 1 lit. b DSGVO. Werbe-E-Mails verschicken wir nicht.',
      'Mitteilungen in der iOS-App gehören ebenfalls zu dieser Bereitstellung und beruhen auf Art. 6 Abs. 1 lit. b DSGVO. Die App schickt sie nur, wenn du sie im Dialog von iOS erlaubt hast; in den iPhone-Einstellungen kannst du das jederzeit zurücknehmen.',
      'Die Karte der App und die Adresssuche beim Erstellen einer Party beruhen auf unserem berechtigten Interesse nach Art. 6 Abs. 1 lit. f DSGVO. Das Interesse ist, dass die App zeigt, wo Partys stattfinden, und dass ein Gastgeber die Adresse auswählen kann, statt sie fehlerfrei abtippen zu müssen. Beides ließe sich ohne diese Dienste nicht sinnvoll bauen.',
      'Meldungen und Blockierungen verarbeiten wir, um die Nutzungsbedingungen durchzusetzen und Nutzerinnen und Nutzer voreinander zu schützen — für dich Art. 6 Abs. 1 lit. b DSGVO, für die gemeldete oder blockierte Person Art. 6 Abs. 1 lit. f DSGVO: unser berechtigtes Interesse an einer App, in der niemand belästigt wird. Auf dasselbe Interesse stützt sich der Wortfilter im Chat: Bevor eine Nachricht gespeichert wird, prüft der Server, ob sie ein Wort aus einer festen Liste von Beleidigungen und Hassparolen enthält, und weist sie dann ab. Gespeichert wird dabei nichts.',
      'Nachrichten über das Kontaktformular bearbeiten wir, um deine Anfrage zu beantworten — Art. 6 Abs. 1 lit. f DSGVO: unser berechtigtes Interesse, erreichbar zu sein und Fragen zu beantworten. Geht es um dein Konto oder die Nutzung der App, ist die Grundlage Art. 6 Abs. 1 lit. b DSGVO.',
      'Den technisch sicheren Betrieb — Server-Protokolle, Abwehr von Missbrauch, Verfügbarkeit — stützen wir ebenfalls auf Art. 6 Abs. 1 lit. f DSGVO.',
      'Müssen wir gesetzlichen Pflichten nachkommen, etwa einer Auskunft gegenüber einer Behörde, ist die Grundlage Art. 6 Abs. 1 lit. c DSGVO.',
    ],
  },
  {
    heading: '6. Wer deine Daten in der App sieht',
    paragraphs: [
      'Angemeldete Personen sehen in der App alle Partys, die noch nicht vorbei sind, öffentliche wie private, mit Titel, Hintergrundbild, Datum, Uhrzeit und dem Vor- und Nachnamen und Bild des Gastgebers. Öffnen sie eine Party, sehen sie zusätzlich Kategorie, Beschreibung, Motto, Dresscode, Mindestalter, Preis, Veranstalter und Gästezahl. Den Website-Link einer Party sehen dieselben Personen wie ihre Adresse.',
      'Die Gästeliste einer Party zeigt Vorname, Nachname, Profilbild beziehungsweise Initialen und die Antwort auf die Einladung; wer auf der Warteliste steht, steht dort in der Reihenfolge der Warteliste. Bei einer privaten Party ist sie für jede angemeldete Person sichtbar, die die Party öffnet. Bei einer öffentlichen Party sieht sie nur der Gastgeber. Bei Events, die areuout selbst listet („gelistet von areuout"), zeigt die App keine Namen, nur die Zahl der Zusagen.',
      'Die Adresse und den genauen Punkt auf der Karte einer öffentlichen Party sieht jede angemeldete Person. Bei einer privaten Party sehen sie nur der Gastgeber, wer auf die Einladung geantwortet hat und wer den Einladungslink angemeldet geöffnet hat, bis der Gastgeber den Link zurücksetzt oder die Person von der Gästeliste entfernt. Alle anderen sehen einen ungefähren Punkt.',
      'Antworten auf Umfragen stehen mit Namen und Bild daneben. Bei einer öffentlichen Party sieht sie jede angemeldete Person, bei einer privaten Party nur der Gastgeber und wer auf die Einladung geantwortet hat.',
      'Den Chat einer Party sehen ihr Gastgeber und alle, die auf die Einladung geantwortet haben, auch mit „abgesagt". Sie sehen jede Nachricht mit Vorname, Nachname und Profilbild beziehungsweise Initialen des Absenders, auch Nachrichten, die vor ihrer eigenen Antwort geschrieben wurden. Reaktionen zeigt die App nur als Zahl je Emoji, ohne Namen. Entfernt dich der Gastgeber von der Gästeliste, siehst du den Chat nicht mehr; deine Nachrichten bleiben darin stehen, bis du sie löschst. Löschen kann jede und jeder nur die eigenen Nachrichten, auch der Gastgeber. Events, die areuout selbst listet, haben keinen Chat.',
      'Eine Direktnachricht sehen nur die beiden Personen im Gespräch. Entfernt einer von euch den anderen als Freund, bleibt der Verlauf für beide lesbar, aber niemand kann mehr schreiben. Blockiert einer den anderen, sieht keiner von beiden das Gespräch mehr.',
      'Der Gastgeber kann dich von seiner Gästeliste entfernen. Deine Stimmen und Antworten in seinen Umfragen verschwinden dann mit. Eine Anfrage an eine private Party sieht nur ihr Gastgeber, mit deinem Namen und Bild.',
      'Dein Profil in der iOS-App sieht jede angemeldete Person: deinen Vor- und Nachnamen, dein Profilbild beziehungsweise deine Initialen, die Zahl deiner Freunde, die Zahl der Partys, zu denen du zugesagt hast, die Zahl der Partys, die du hostest oder gehostet hast, und deine kommenden Partys als Gastgeber. Sie finden dich über die Personensuche, die nach Namen sucht und höchstens 20 Treffer zeigt, über einen Link zu deinem Profil, den du teilst, und überall dort, wo du mit einer Party verbunden bist: als Gastgeber, auf einer Gästeliste, bei einer Umfrageantwort, im Chat einer Party oder in einer Anfrage.',
      'Nur deine Freunde sehen zusätzlich, wer deine Freunde sind, alle Partys, zu denen du zugesagt hast, und alle Partys, die du gehostet hast, auch vergangene. Das gilt auch für öffentliche Partys, deren Gästeliste sonst nur der Gastgeber sieht. Wer dir eine Freundschaftsanfrage schickt, sieht, ob sie noch offen ist; lehnst du ab, bekommt er keine Mitteilung, sieht aber wieder „Folgen". Entfernst du jemanden als Freund oder blockierst du ihn, sieht er diese Listen nicht mehr. Wen du blockiert hast oder wer dich blockiert hat, sieht dein Profil nicht und findet dich nicht in der Suche.',
      'Wer den Einladungslink einer Party hat, bekommt auch ohne Konto ihren Titel, ihre Beschreibung, das Datum und das Hintergrundbild zu sehen, als Vorschau des Links. Die Adresse, die Gästeliste und die Umfragen zeigt die App nur angemeldeten Gästen. Der Link ist das einzige Geheimnis, das diese Angaben schützt — gib ihn nur an Menschen weiter, die eingeladen sein sollen.',
      'Ist eine Party vorbei, blendet die App die Adresse aus. Der Link bleibt gültig, die Anschrift steht dann aber nicht mehr darin.',
      'Wird ein Einladungslink in einem Chat geteilt, erzeugt der Messenger daraus eine Vorschau und lädt dafür Titel, Beschreibung und Hintergrundbild von unserem Server. Die Adresse steht bewusst nicht in dieser Vorschau, weil sie sonst in fremden Chatverläufen und auf gesperrten Bildschirmen auftauchen würde.',
      'Profilbilder und Party-Hintergründe liegen in einem öffentlichen Dateispeicher. Wer die Adresse einer solchen Datei kennt, kann das Bild auch ohne Konto abrufen, solange es dort liegt. Lädst du ein neues Bild hoch oder wechselst du zurück zu den Initialen, wird das alte gelöscht und seine Adresse ungültig.',
      'Meldungen liest nur der Betreiber, niemand sonst in der App, auch nicht die gemeldete Person. Wen du blockiert hast, siehst nur du.',
      'Deine E-Mail-Adresse sehen andere Nutzerinnen und Nutzer nicht.',
      'Es findet kein Verkauf statt und keine Weitergabe zu Werbezwecken. Außerhalb der App bekommen deine Daten nur die Dienstleister aus dem nächsten Abschnitt zu sehen, und die nur, soweit sie sie für ihre Aufgabe brauchen.',
    ],
  },
  {
    heading: '7. Dienstleister und externe Dienste',
    paragraphs: [
      'Supabase (Supabase Inc., USA) betreibt Datenbank, Nutzerkonten und Dateispeicher. Die Server stehen in Frankfurt am Main, AWS-Region eu-central-1, also in der EU — nachgemessen, nicht abgeschrieben. Bei jeder Abfrage protokolliert Supabase technische Angaben, darunter IP-Adresse, Herkunftsland, Browserkennung und die aufgerufene Adresse. Mit Supabase besteht ein Vertrag zur Auftragsverarbeitung nach Art. 28 DSGVO.',
      'Cloudflare (Cloudflare, Inc., USA) liegt technisch vor der Datenbank und dem Bildspeicher von Supabase und sichert die Verbindung ab. Jede Abfrage und jeder Bildabruf läuft darüber, wobei deine IP-Adresse verarbeitet wird. Die Verarbeitung erfolgt in einem weltweiten Netz, in der Regel am nächstgelegenen Standort. Wir sind bei Cloudflare nicht selbst Kunde: Der Dienst ist Supabase vorgeschaltet und über deren Vertrag als Unterauftragsverarbeiter nach Art. 28 Abs. 2 und 4 DSGVO eingebunden.',
      'Vercel (Vercel Inc., USA) hostet die Website www.areuout.com. Von dort lädt die App die vorgegebenen Hintergrundbilder und diese Rechtstexte, und dorthin führen geteilte Links und der Link zum Zurücksetzen des Passworts. Beim Aufruf entstehen technisch notwendige Server-Protokolle, darunter IP-Adresse, Zeitpunkt und aufgerufene Adresse. Auch mit Vercel besteht ein Vertrag zur Auftragsverarbeitung nach Art. 28 DSGVO.',
      'Resend (Plus Five Five, Inc., 2261 Market Street #5039, San Francisco, CA 94114, USA) verschickt die E-Mails der App: den Bestätigungscode bei der Anmeldung und die Nachricht zum Zurücksetzen des Passworts. Übertragen werden dabei deine E-Mail-Adresse und der Inhalt der jeweiligen Nachricht; die Verarbeitung findet in den USA statt. Bis zur Umstellung auf Resend übernimmt diesen Versand der Standarddienst von Supabase. Außerdem leitet Resend die Nachrichten aus dem Kontaktformular der Website an unser Postfach weiter, mit den Angaben aus Abschnitt 4; dieses Postfach führt Google Mail. Mit Resend besteht ein Vertrag zur Auftragsverarbeitung (Data Processing Addendum), der Teil der Nutzungsbedingungen von Resend ist.',
      'Geht eine Meldung ein, erfährt der Betreiber das per E-Mail, ebenfalls über Resend. Diese Benachrichtigung enthält nur eine zufällige Kennnummer der Meldung, ihre Art, den gewählten Grund und den Zeitpunkt — keinen Namen, keine E-Mail-Adresse, keine Party und keinen Wortlaut. Wer gemeldet hat und wer gemeldet wurde, steht nur in unserer Datenbank. Die Benachrichtigung geht an die Adresse aus Abschnitt 2, deren Postfach Google Mail führt.',
      'Apple Karten, Kartendarstellung (Apple Distribution International Limited): Die Karten der App kommen von Apple, auf Explore und bei einer Party. Dabei gehen deine IP-Adresse und der angezeigte Kartenausschnitt an Apple, sobald eine Karte angezeigt wird. Dein Standort wird dabei nicht abgefragt.',
      'Tippst du bei einer Party auf „Route anzeigen", öffnet sich Apple Karten oder Google Maps mit der Adresse als Ziel. Dann gelten deren Bestimmungen.',
      'Tippst du bei einer Party auf „Website öffnen", öffnet sich die Seite in Safari. Dann gelten die Bestimmungen dieser Website. areuout überträgt dabei nichts über dich.',
      'areuout listet zusätzlich öffentliche Veranstaltungen in Leipzig, die ein automatischer Suchdienst auf öffentlichen Webseiten findet. Jede wird vor der Veröffentlichung von uns geprüft und als „gelistet von areuout" gekennzeichnet. Gespeichert werden nur Angaben, die auf der Quellseite öffentlich stehen: Name, Datum, Ort, Preis, Veranstalter und der Link zur Quelle. Die Suche und das Auslesen übernimmt Anthropic (Anthropic, PBC, USA); dabei gehen keine Daten von Nutzerinnen und Nutzern an Anthropic. Grundlage ist unser berechtigtes Interesse nach Art. 6 Abs. 1 lit. f DSGVO, Partys in Leipzig auffindbar zu machen. Bist du Veranstalter und möchtest nicht gelistet werden, wähle bei der Party „Melden" → „Ich bin der Veranstalter"; wir entfernen das Event und nehmen die Quelle nicht wieder auf.',
      'Google Sign-In (Google Ireland Limited): nur, wenn du dich für die Anmeldung mit Google entscheidest, über das Anmeldefenster von Google. Wir erhalten dabei deine E-Mail-Adresse, eine Kennung deines Google-Kontos, deinen Namen und die Adresse deines Google-Profilbilds und legen sie in deinem Konto ab. Für dein Profil in areuout nutzt die App davon nichts; Namen und Bild gibst du dort selbst an. Google erfährt, dass du dich bei areuout anmeldest. Wählst du diesen Weg nicht, wird nichts an Google übertragen.',
      'Mit Apple anmelden (Apple Distribution International Limited, Hollyhill Industrial Estate, Hollyhill, Cork, Irland): nur in der iOS-App und nur, wenn du dich dafür entscheidest. Wir erhalten dabei eine Kennung deines Apple-Accounts und deine E-Mail-Adresse — oder, wenn du deine Adresse bei Apple verbirgst, eine Weiterleitungsadresse von Apple, über die unsere E-Mails dich erreichen. Bei der ersten Anmeldung schickt Apple außerdem deinen Namen mit; wir legen ihn in deinem Konto ab und schlagen ihn dir beim Einrichten deines Profils vor. Apple erfährt, dass du dich bei areuout anmeldest. Löschst du dein Konto in der iOS-App, bestätigst du einmal mit Apple, und die App beendet die Anmeldung mit Apple auch dort. Klappt das nicht, kannst du dein Konto trotzdem löschen und die Verbindung selbst in den Einstellungen deines Apple-Accounts beenden.',
      'Apple Push Notification Service (Apple Distribution International Limited) stellt die Mitteilungen der iOS-App zu. Dafür gehen das Token deines Geräts, der Titel der Party, ein fester Satz und eine Kennung der Party an Apple, bei einer angenommenen Freundschaftsanfrage statt der Party die Kennung der Person, bei einer Direktnachricht die Kennung des Gesprächs. Erstellt ein Freund eine Party, geht zusätzlich sein Vorname an Apple. Nie dabei sind Adresse und Uhrzeit. Verschickt werden sie von Supabase aus; die Tokens liegen dort in der Datenbank in Frankfurt.',
      'Apple Karten, Adresssuche (Apple Distribution International Limited): Die Adresssuche beim Erstellen oder Bearbeiten einer Party deine Eingabe an Apple — schon während du tippst, also nicht erst beim Absenden. Übertragen werden der eingegebene Text, die ausgewählte Adresse und deine IP-Adresse. Dein Standort wird dabei nicht abgefragt.',
      'Google und Apple sind an dieser Stelle keine Auftragsverarbeiter: Bei der Anmeldung mit Google oder Apple, bei den Mitteilungen über Apple, der Adresssuche und der Karte entscheiden sie selbst über die Verarbeitung und sind dafür eigenständig verantwortlich. Ein Vertrag nach Art. 28 DSGVO besteht mit ihnen deshalb nicht — sie handeln nicht auf unsere Weisung, sondern nach ihren eigenen Bestimmungen.',
      'Analyse-, Werbe- oder Fehlerüberwachungsdienste setzen wir nicht ein. Auch die Schriftarten der Website liegen auf unserem eigenen Server: Beim Laden einer Seite geht deshalb keine Anfrage an einen Schriften-Server von Google.',
    ],
  },
  {
    heading: '8. Übermittlung in Länder außerhalb der EU',
    paragraphs: [
      'Die Daten, die die App selbst speichert, liegen in der EU. Bei Cloudflare, Vercel, Google und Apple lässt sich eine Verarbeitung in den USA nicht ausschließen, beim Mailversand über Resend findet sie dort statt. Supabase ist ein US-Unternehmen, auch wenn seine Server für dieses Projekt in Frankfurt stehen.',
      'Google, Cloudflare und Resend sind nach dem EU-US Data Privacy Framework zertifiziert. Für sie stützt sich die Übermittlung auf den Angemessenheitsbeschluss der EU-Kommission vom 10. Juli 2023 und ergänzend auf die Standardvertragsklauseln der EU-Kommission.',
      'Bei Apple stützt sich eine Übermittlung in die USA nach Apples eigenen Angaben auf die Standardvertragsklauseln der EU-Kommission.',
      'Bei Supabase und Vercel stützt sie sich auf die Standardvertragsklauseln der EU-Kommission, die Bestandteil der jeweiligen Verträge zur Auftragsverarbeitung sind.',
      'Eine Kopie der vereinbarten Garantien kannst du unter der oben genannten Adresse anfordern.',
    ],
  },
  {
    heading: '9. Cookies und Speicherung auf deinem Gerät',
    paragraphs: [
      'Die App speichert das Anmelde-Token, mit dem du angemeldet bleibst, im Schlüsselbund deines iPhones. Dazu merkt sie sich auf dem Gerät einige Einstellungen, etwa ob ein Hinweis schon angezeigt wurde. Das ist technisch notwendig, verlässt dein Gerät nicht und verschwindet, wenn du dich abmeldest beziehungsweise die App löschst.',
      'Die Website setzt nur ein Cookie, und nur, wenn du über den Link aus der E-Mail dein Passwort zurücksetzt: das Anmelde-Token von Supabase, damit das neue Passwort deinem Konto zugeordnet werden kann. Es kann aus technischen Gründen auf mehrere Teil-Cookies aufgeteilt sein. Wer die Website sonst besucht, bekommt kein Cookie.',
      'Es gibt keine Analyse-, Tracking- oder Werbe-Cookies. Deshalb fragt auch niemand nach einer Cookie-Einwilligung: Für technisch notwendige Cookies ist nach § 25 Abs. 2 Nr. 2 TDDDG keine erforderlich.',
    ],
  },
  {
    heading: '10. Server-Protokolle',
    paragraphs: [
      'Wie jeder Webserver protokollieren die Server unserer Dienstleister automatisch Angaben, die die App oder dein Browser mitschickt: App- oder Browsertyp und -version, Betriebssystem, Herkunftsseite, Hostname, Uhrzeit der Anfrage und IP-Adresse.',
      'Diese Daten werden nicht mit anderen Quellen zusammengeführt und nicht dazu verwendet, dich wiederzuerkennen. Grundlage ist Art. 6 Abs. 1 lit. f DSGVO: Ein Dienst, der nicht protokolliert, lässt sich weder betreiben noch absichern.',
      'Die Protokolle löschen die Anbieter nach ihren eigenen Fristen. Wir nutzen bei allen die kostenlosen Tarife, in denen die kürzesten Aufbewahrungszeiten gelten.',
    ],
  },
  {
    heading: '11. Wie lange wir speichern, und wie du löschst',
    paragraphs: [
      'Deine Daten bleiben gespeichert, solange dein Konto besteht. Eine darüber hinausgehende Frist gibt es nicht: Wir sind kein Unternehmen und unterliegen keinen steuer- oder handelsrechtlichen Aufbewahrungspflichten.',
      'Löschst du dein Konto unter „Profil → Einstellungen → Account verwalten", entfernt die App zuerst die Bilder, die du hochgeladen hast: dein Profilbild und die Hintergrundbilder deiner Partys. Erst wenn davon keines mehr im Speicher liegt, lässt die Datenbank das Löschen zu; bleibt eines zurück, bleibt auch dein Konto bestehen, und du kannst es noch einmal versuchen. Dann werden dein Profil, deine Partys, deine Zu- und Absagen und deine Umfrageantworten unwiderruflich entfernt — auch die Antworten, die du bei Partys anderer gegeben hast. Das geschieht sofort und vollständig, nicht als Markierung zum späteren Löschen. Automatische Sicherungskopien der Datenbank gibt es in unserem Tarif nicht, aus denen etwas zurückkehren könnte.',
      'Deine Meldungen, Meldungen über dich und deine Liste blockierter Personen werden mit deinem Konto gelöscht, Meldungen zu einer Party mit der Party.',
      'Mit deinem Konto werden auch deine Gespräche in Direktnachrichten gelöscht, und zwar vollständig: auch die Nachrichten deines Gegenübers darin.',
      'Deine Chat-Nachrichten und Reaktionen werden mit deinem Konto gelöscht, in allen Chats. Eine einzelne Nachricht kannst du jederzeit selbst löschen; ihre Reaktionen verschwinden mit ihr.',
      'Deine Freundschaften, offenen Freundschaftsanfragen und gemerkten Partys werden mit deinem Konto gelöscht. Eine Freundschaft oder Anfrage endet außerdem, sobald du oder die andere Person sie entfernt, ablehnt oder zurückzieht oder einer von euch den anderen blockiert. Eine gemerkte Party verschwindet, wenn du den Stern wieder antippst oder die Party gelöscht wird.',
      'Löschst du eine einzelne Party, verschwinden damit auch die Zusagen, Umfragen, Antworten und der Chat zu dieser Party sowie ihr Hintergrundbild.',
      'Nachrichten aus dem Kontaktformular löschen wir aus unserem Postfach, sobald deine Anfrage erledigt ist und kein Grund besteht, sie aufzubewahren.',
      'Für die Protokolle der Dienstleister gilt Abschnitt 10.',
    ],
  },
  {
    heading: '12. Deine Rechte',
    paragraphs: [
      'Du hast das Recht auf Auskunft über die zu dir gespeicherten Daten (Art. 15 DSGVO), auf Berichtigung (Art. 16), auf Löschung (Art. 17), auf Einschränkung der Verarbeitung (Art. 18), auf Datenübertragbarkeit (Art. 20) und auf Widerspruch (Art. 21, siehe den nächsten Abschnitt).',
      'Eine erteilte Einwilligung — etwa für ein hochgeladenes Bild — kannst du jederzeit mit Wirkung für die Zukunft widerrufen. Das Bild zu entfernen genügt dafür.',
      'Für Auskunft und Löschung genügt in der Regel die App selbst: Dein Profil zeigt die gespeicherten Angaben, und „Account löschen" entfernt alles. Für alles Weitere schreib uns an die in Abschnitt 2 genannte Adresse; wir antworten innerhalb der gesetzlichen Frist von einem Monat.',
      'Du kannst dich außerdem bei einer Datenschutz-Aufsichtsbehörde beschweren — bei der für Leipzig zuständigen sächsischen Aufsichtsbehörde oder bei der Behörde deines Wohnorts oder Arbeitsplatzes. Dieses Recht besteht unabhängig von jedem anderen Rechtsbehelf.',
    ],
  },
  {
    heading: '13. Widerspruchsrecht nach Art. 21 DSGVO',
    paragraphs: [
      'Soweit wir Daten auf Grundlage eines berechtigten Interesses nach Art. 6 Abs. 1 lit. f DSGVO verarbeiten — das betrifft die Karte, die Adresssuche, die Server-Protokolle, die Liste öffentlicher Veranstaltungen, Meldungen und Blockierungen sowie den Wortfilter im Chat —, hast du das Recht, aus Gründen, die sich aus deiner besonderen Situation ergeben, jederzeit Widerspruch gegen diese Verarbeitung einzulegen.',
      'Legst du Widerspruch ein, verarbeiten wir die betroffenen Daten nicht mehr, es sei denn, wir können zwingende schutzwürdige Gründe nachweisen, die deine Interessen, Rechte und Freiheiten überwiegen, oder die Verarbeitung dient der Geltendmachung, Ausübung oder Verteidigung von Rechtsansprüchen.',
      'Ein Widerspruch genügt formlos an die in Abschnitt 2 genannte Adresse.',
      'Direktwerbung betreiben wir nicht, weder per E-Mail noch in der App. Ein Widerspruch dagegen geht deshalb ins Leere — es gibt nichts, dem zu widersprechen wäre.',
    ],
  },
  {
    heading: '14. Keine automatisierten Entscheidungen',
    paragraphs: [
      'Es findet keine automatisierte Entscheidungsfindung im Sinne von Art. 22 DSGVO statt und kein Profiling. Die App bewertet dich nicht, erstellt kein Punktesystem und trifft keine Entscheidungen über dich.',
      'Der Wortfilter im Chat und in Direktnachrichten ist keine solche Entscheidung: Er prüft nur den Text einer einzelnen Nachricht gegen eine feste Wortliste und hält sie zurück. Er merkt sich nichts und hat keine Folgen für dein Konto.',
      'Es gibt auch keine Empfehlungen, die aus deinem Verhalten berechnet werden: Alle sehen dieselben Partys, nach Datum sortiert.',
    ],
  },
  {
    heading: '15. Datensicherheit',
    paragraphs: [
      'Jede Verbindung der App und der Website ist mit TLS verschlüsselt. Im Browser erkennst du das am https:// in der Adresszeile und am Schloss-Symbol.',
      'Der Zugriff auf die Datenbank ist zeilenweise abgesichert: Jede Abfrage wird auf dem Server daraufhin geprüft, ob das anfragende Konto die betreffende Zeile überhaupt sehen darf. Das gilt auch dann, wenn jemand die App umgeht und direkt mit der Datenbank spricht.',
      'Passwörter werden nur als Hash gespeichert, hochgeladene Bilder vor dem Speichern von ihren Kameradaten befreit.',
      'Einen absoluten Schutz vor unbefugtem Zugriff gibt es technisch nicht. Auch die Datenübertragung im Internet — etwa per E-Mail — kann Sicherheitslücken aufweisen.',
    ],
  },
  {
    heading: '16. Werbe-E-Mails an uns',
    paragraphs: [
      'Der Nutzung der im Impressum veröffentlichten Kontaktdaten zur Übersendung nicht ausdrücklich angeforderter Werbung wird hiermit widersprochen.',
    ],
  },
  {
    heading: '17. Änderungen dieser Erklärung',
    paragraphs: [
      'Wir passen diese Erklärung an, wenn sich die App oder die Rechtslage ändert. Es gilt die jeweils hier veröffentlichte Fassung; das Datum oben zeigt den Stand.',
      'Ändert sich etwas Wesentliches — ein neuer Dienstleister, ein neuer Zweck —, weisen wir in der App darauf hin, bevor es wirksam wird.',
    ],
  },
]

export const DATENSCHUTZ: LegalDocument = {
  title: 'Datenschutz',
  updated: '27. Dezember 2026',
  sections: SECTIONS,
}
