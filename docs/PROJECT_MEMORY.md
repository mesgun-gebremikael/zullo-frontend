# ZULLO – bestående projektanteckningar

Uppdaterat 2026-11-26. Se också funktions- och lanseringsguiderna i docs/. Detta är sparade projektanteckningar, inte en schemalagd avisering.

## Uppskjutet av användaren
Resend/domän/SMTP skjuts upp uttryckligen. Påminn vid nästa arbete med registrering eller lanseringsförberedelser om: egen domän, Resend-konto, DNS-verifiering, API-nyckel som Render-hemlighet och verkligt inkorgstest. Ingen betaltjänst ska aktiveras. Guiden ligger i backend docs/RESEND_SETUP.md. Ny e-postregistrering är avsiktligt stängd med503 utan fungerande SMTP; befintlig login bevaras. Återinför aldrig obekräftade konton som genväg.

## Tidigare arbete
- Flutter-officiell lokalisering: 40 språk,544 kompletta UI-texter per språk, automatiskt/manuellt språkval, engelskt reservspråk och RTL. Modersmålsgranskning kvarstår.
- Profil-/chattgalleri, blockeringskort, modernare swipe/profil/navigation, religion och valfria samtalsfrågor. Upp till3 frågor med äldre svar bevarade. Hitta nya vänner.
- Automatisk GPS under användning/resume efter tillåtelse, ingen bakgrundsspårning; verklig radie-/åldersfallback med18+- och sekretessgränser.
- Verifierad mejlkod före nytt User/JWT, TLS-SMTP och begränsade försök/återförsök.
- Matchnotiskö, privat generisk meddelandepush och versionerad installationsägare vid kontobyten.
- Ett Premium med månad/år, separat Superlike/Boost-plånbok, verifierade serverrättigheter och kvittoskydd. Betalningar fortsatt avstängda. Okända avbrutna köp utan kvitto behöver auktoritativ återhämtning och butikstester före aktivering.
- GPS-kompatibilitetspatch och Java17-byggverktyg; varningar döljs inte.
- Senaste föregående kontroll:394 Fluttertester,311 servertester, ren Flutteranalys, PostgreSQL migration/konkurrens och servercontainer gröna. Slutlig Android/iOS-CI måste kontrolleras på rätt revision, tidigare resultat ska inte antas gälla nya ändringar.
- PR26 frontend (5aa569e) och PR22 backend (eb76ad8), ingen agentmerge eller produktion. Aktuell GitHubstatus behöver hämtas.

## Nytt uppdrag
Granska frontend och backend, förbättra konkret påvisade problem från A–Ö utan att förstöra befintligt. Fokus snabb mobilnavigation, lätta swipegester, snabba tydliga köpflöden och iOS/Android. Referensvideo: Instagram8.44sek,60fps, snabb flikväxling med bevarat innehåll och glidande markering. Emulatortest i debug kan inte bevisa fysisk telefons bildfrekvens.

## Tillstånd och lanseringsgränser
Tekniska beslut/fixar/tester och parallella agenter godkända. Ingen destruktiv databasändring, viktig dataradering, produktionspublicering eller betaltjänstaktivering utan separat godkännande. GPS, verkliga bilder/push, köp-/kvittosandbox, säker lagringsuppgradering, signering/APNs och språkgranskning måste verifieras före lansering.

## Dagens förbättringar av mobilflyt
Navigation behåller flikarnas innehåll och pausar dolda animationer; chattkvitton bygger inte om hemskärmen. Profil-/plånbokshämtningar samordnas och gamla kontosvar ignoreras. Swipe börjar animeras före nätverkssvar, förhindrar dubbeltryck och återställer vid fel/avbruten gest. Rewind, feed och swipe skyddas mot överlapp. Serverns feedfrågor har minskats från8 till3 och kvittohistorik hämtas i en batch med oförändrade ägar-/återbetalningsskydd. Köpknappen visar arbete direkt och kontot kontrolleras före butikens köpstart. Inga riktiga betalningar eller mejltjänster aktiverade. Se MOBILE_SMOOTHNESS_REVIEW.md (frontend) respektive MOBILE_PERFORMANCE_REVIEW.md (backend).

## Release-signering förberedd
Androids releasebygge får inte längre använda debugnyckeln. Ägarens nyckel kan anges via git-ignorerad android/key.properties eller ZULLO_ANDROID-signeringens miljövariabler. Saknade uppgifter stoppar releasebygget; vanlig emulatorstart fungerar utan dem. Se ANDROID_RELEASE_SIGNING.md. Ingen permanent nyckel har skapats åt ägaren, ingen appidentitet ändrad och ingen publicering/betalning aktiverad. Riktig ägarnyckel, butikskonfiguration och sandboxprov återstår.

## Sparade kvitton och återhämtning
Kända kvitton återhämtas via serververifiering efter autentiserad appstart/foreground samt i Premium. Ingen automatisk ny debitering eller native restore körs. Lokala slump-ID:n skyddar nya köpförsök mot gamla callbacks även vid identiska tidsstämplar; äldre poster bevaras. ID:t är inte betalningsbevis och löser inte kvittolösa avbrott. Se PURCHASE_RECOVERY.md. Backend har JWT-konfigurationsskydd och en isolerad riktig PostgreSQL-återställningskontroll, se respektive backendguide. Faktiska leverantörsbackuper, butikskoppling och telefon-/sandboxprov återstår.

## Aktiv sjuminutersgranskning 27 november 2026
Profilsparning tar nu en oföränderlig JSON-bild av det skickade formuläret före första väntan på autentiseringslagringen, så senare ändringar av bilder/intressen/svar inte ändrar anropet. Premium pausar Boost-timern i bakgrunden och slutar rita om efter utgången tid; aktiv nedräkning återupptas korrekt. Bildgalleriets byte från sista bild till kortare/tom lista och tillbaka är regressionstestat utan produktändring.
Lokalt: 446 apptester, 327 servertester, ren Flutter-analys och 40 kompletta språkkataloger. Backend stoppar nya lösenord över 72 UTF-8-byte för att undvika BCrypt-trunkering, med bevarad äldre inloggning. Lokaliserad klientförklaring av den nya maxgränsen återstår före lansering. Ingen ändrad hashmodell eller databas. Native-CI på denna revision inväntas, inte en del av sju minuters väntan. SMTP/domän är fortsatt pausat; betalningar/produktion aktiveras inte.

## Fullständig inställningsgranskning 27 november 2026
Alla synliga inställningskategorier och länkade kontroller har kartlagts i docs/SETTINGS_AUDIT.md. Sekretessval läses från server före ändring och skickas separat; fel visar återförsök. Kontobyten skyddas även under väntan på säker lagring. Paus/blockering har säkrare återförsök och skydd mot dubbel avblockering. Platsreglage och äldre åldersintervall har regressionstester. Språkval tål asynkron avslutning; Android/iOS får lokaliserad länk till mobilens inställningar. Registreringens 72 UTF-8-bytegräns har nu lokaliserad förklaring utan att ändra äldre inloggning. 40 språk med547 texter per språk; språkgranskning av modersmålstalare kvarstår.
Lokalt:484 Fluttertester,332 servertester, ren Flutteranalys, katalog-/native-notis- och Android/iOS-konfigurationskontroller godkända. Senaste native-CI inväntas separat. Telefonprov krävs för GPS, OS-notislänk och verklig push. Profilverifiering och egna notiskategorireglage är inte implementerade; e-post är skrivskyddad. SMTP/Resend/domän är fortsatt pausat. Inga betaltjänster, migrationer, merge eller produktion aktiverade.

## Reglagens flyt 27 november 2026
Ålders-/avståndsdragning gör inga nätverks- eller lagringsanrop före Spara. Hela panelen byggdes tidigare om vid varje värde; nu byggs endast respektive reglagekort om med separata ValueNotifier som stängs vid dispose. 24 riktade tester godkända inklusive4 nya riktiga gesttester för Android/iOS +engelska/arabiska RTL, oberoende omritning, korrekt slutvärde, inga sparningar under dragning och låsta kontroller vid sparning. Ren Flutteranalys. Ingen design/API/betalningsändring. Föregående inställningsrevision1e8de1f har nu helt grön CI45929299841 inklusive Android/native, iOS och webb. Den nya reglagerevisionens CI måste bedömas separat; telefonernas faktiska bildfrekvens är inte mätt.

## Kundspråk och översättningsgranskning 28 november 2026
Alla40 valbara språk samtzhbaskatalog har AI-granskats semantiskt mot engelska.551 kompletta UI-texter per språk efter rättningar av bland annat arabiskaGPS,thailändskaSwipe,inkluderande18-årsgräns, mottagnaSuperlikes,utgångenuppladdning och betalningsperioder. Det är AI-granskning, inte oberoende modersmålscertifiering.
Okända API-/betalningsfel visas som säker lokaliserad återförsökstext, kända fel behåller specifik instruktion och användarnas egna texter ändras inte. Push använder systemmarkör i automatiskt läge så OS-språk följs även med stängd app; manuellt appspråk skickas med installationsversion och används av servern. Även växling mellan manuellt/automatiskt med samma synliga språk synkroniseras. Verifieringsmejl har40 mallar och register/återsändning skickar upplöst appspråk; SMTP är fortsatt pausat och ingen kodverifiering kringgås.
494 apptester och352 servertester godkända, ren Flutteranalys,40UI/native-notiskataloger ochgenereradpush-/mejlkatalog godkända. Riktig isoleradPostgreSQL-kontroll passerade. Backendb063aa8 CI46198811969 heltgrön; frontendens nya native-CI inväntas separat. Första fulla appkörningen upptäckte gamla hårdkodade testtexter; uppdaterade tester bevarar beteende-/återförsökskontroller och sista fulla körningen är grön.
Se docs/CUSTOMER_LANGUAGE_REVIEW.md och docs/language-reviews. Backend har additiv nullable installationsspråkkolumn: ingen produktionsmigration utförd. Appar/OS styr själva Apple/Google-betalningsrutor och behörighetsdialoger. Riktiga telefon-/inkorgs-/butikstester återstår. Inga betaltjänster, SMTP eller produktion aktiverade; ingen merge.

## Aktiveringsförberedelse 29 november 2026
Användaren vill gå vidare med allt inklusive riktiga betalningar, men bekräftar att inga Apple-/Google-utvecklarkonton har skapats. Inga sådana konton eller avgifter har aktiverats. Konfiguration, produktkopplingar och riktiga sandbox-/telefonprov krävs före liveköp. Tidigare paus av mejlsteg är inte ett tekniskt godkännande av leverans: ägardomän/leverantör måste fortfarande ordnas innan SMTP kan fungera.
Senaste tidigarefrontend abfad29 har nu heltgrön Android/iOS/webb-CI; backendb063aa8 också heltgrön. Ny konkret förbättring: nativeköpets produkt och transaktions-ID valideras mot valt paket före kvittolagring. Mismatch efter nativeanrop behåller osäkerhetsspärren och gör ingen ny debitering/ledgerklarering.35 riktade köp-/kö-/kvittotester godkända och analys av3 berörda filer utan anmärkningar. Fullständigt kvittolöst avbrott behöver fortfarande auktoritativ native-/butikskoppling; enkel SDKuppgradering löser inte detta. Ingen produktion, merge, kunddebitering eller ny betaltjänst.

## Självständig lanseringsgranskning 5 december 2026
Användaren vill att allt möjligt arbete fortsätter självständigt medan butikskonton väntar. Reproducerad gammal profil på skärmen efter kontobyte rättad med omedelbar sessionsprenumeration; även täckt profil och blockering regressionstestade. Galleri-/avståndstexter använder befintlig lokalisering. Sparade köp validerar produkt, transaktions-ID, butik och identitetsnamnrymd innan lagring/läsning; inkonsekventa data raderas inte och spärren släpps inte. Äldre exakta kvitton och RevenueCat-aliaser bevaras. Serverns abonnemangsarbetare roterar genom begränsade batcher så100 beständiga providerfel inte hindrar andra förnyelser; inga rättigheter ges på misslyckad kontroll.
520 fulla Fluttertester och353 fulla Release-servertester godkända, inga överhoppade servertester eller kompilatorvarningar, ren Flutteranalys.40UI/native-/serverpush-/mejlkataloger samt Android/iOS-konfiguration validerade. Tidigare frontendde51a43 har helt grön native/webb-CI; nya revisioners CI behöver kontrolleras separat. Se docs/RELEASE_READINESS.md.
Ingen migration, kunddebitering, SMTP-aktivering, ny betaltjänst, merge eller produktion. Butikskonton, signering, faktiska sandboxköp/kvittolös återhämtning, ägardomän/inkorgstest, riktiga telefonprov och drift-/policykontroller återstår.
