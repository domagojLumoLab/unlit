# Popis za provjeru na uređaju: Unlit na iPhoneu 14

Ručna završna provjera (Task 16). Radi je vlasnik na pravom iPhoneu 14, ne na simulatoru. Gate rezultati su u `docs/gate-result.md`.

Napomena o jeziku: sučelje appa je samo na engleskom, njemačkom, francuskom, španjolskom i talijanskom. Na hrvatskom uređaju vidiš engleske oznake, pa su u ovom popisu navedene točne engleske oznake u navodnicima.

Priprema:
- Release ili Debug build instaliran na iPhone 14 (Model Lab je samo u DEBUG postavkama, nije dio normalnog toka).
- Za mjerenje memorije: Xcode memory gauge (Debug navigator) ili Instruments (Allocations / Activity Monitor).
- Svaka stavka: označi kvačicu tek kad je ishod kao u „Prolazi ako".
- Rezultate upiši na kraju, u odjeljak „Rezultati".

## 1. Onboarding (oba puta)

- [ ] **1.1 Prvi prolaz.** Obriši app, instaliraj ponovno, prođi cijeli onboarding do glavnog ekrana.
  Prolazi ako: nema rušenja, prvi ekran je učitavanje pa onboarding (ne Model Lab), na kraju se otvara glavni ekran.
- [ ] **1.2 Drugi prolaz.** Obriši app ponovno i prođi onboarding s drugačijim odabirima (npr. drugi datum prestanka ili drugi način).
  Prolazi ako: sve prolazi, uneseni podaci se vide na glavnom ekranu. Nakon gašenja i ponovnog otvaranja app ide ravno na glavni ekran, bez onboardinga.
- [ ] **1.3 Model Lab nije na početku.** U Release buildu (Xcode: Edit Scheme → Run → Release, instalacija na uređaj) otvori karticu „Settings".
  Prolazi ako: nema stavke „Model Lab". (U Debug buildu stavka postoji samo u Settings.)

## 2. Preuzimanje modela

- [ ] **2.1 Samo Wi-Fi.** Isključi Wi-Fi, ostavi mobilne podatke, pokreni preuzimanje modela (u Settings → „Coach model" ili tijekom onboardinga).
  Prolazi ako: preuzimanje ne kreće preko mobilnih podataka, piše „Waiting for Wi-Fi" (onboarding) odnosno „Waiting for Wi-Fi to download the model." (Settings).
- [ ] **2.2 Preuzimanje preko Wi-Fija.** Uključi Wi-Fi.
  Prolazi ako: napredak raste do 100 %, model se označi kao spreman, bez rušenja.
- [ ] **2.3 Prekid i nastavak.** Pokreni preuzimanje ispočetka (Settings → „Delete the model" ako treba). Na ~40 % isključi Wi-Fi, pa ugasi app (swipe up). Ponovno uključi Wi-Fi i otvori app.
  Prolazi ako: preuzimanje se nastavlja bez ponovnog početka: već preuzete datoteke se preskaču, pa postotak ne pada na 0 % (može se vratiti na početak datoteke koja je bila u tijeku, jer se model preuzima datoteku po datoteku).
- [ ] **2.4 Brisanje modela.** U Settings → Coach model dodirni „Delete the model" i potvrdi „Delete". Provjeri prostor: iOS Settings → Općenito → Pohrana → Unlit.
  Prolazi ako: veličina appa padne za ~3,5 GB, a app bez AI-ja i dalje radi, a nudi se „Download again (Wi-Fi only)".

## 3. SOS

- [ ] **3.1 SOS bez AI-ja.** Dok model nije preuzet (ili je obrisan), otvori SOS.
  Prolazi ako: disanje i fiksni odgovori rade, nema greške ni zamrzavanja.
- [ ] **3.2 SOS s AI-jem.** Uz preuzet model otvori SOS i napiši običnu želju za cigaretom (npr. „I really want a cigarette right now").
  Prolazi ako: stiže normalan AI odgovor na jeziku uređaja/appa.
- [ ] **3.3 Brz prvi odgovor.** Ugasi app potpuno, pokreni ga, pričekaj ~20 s (pozadinsko zagrijavanje) i odmah otvori SOS te pošalji poruku.
  Prolazi ako: prvi odgovor počinje za 3 s ili manje (gate: hladni start je bio 8,9 s bez zagrijavanja).
- [ ] **3.4 Prekid generiranja.** Pošalji poruku i dok se odgovor još generira zatvori/prekini SOS. Odmah otvori novi SOS i pošalji poruku.
  Prolazi ako: nema rušenja, nema zamrzavanja, iOS ne ugasi app (jetsam), novi odgovor stiže.
- [ ] **3.5 Limit od 6 AI odgovora.** U jednom SOS-u pošalji običnu poruku o želji za cigaretom 6 puta (računaju se samo AI odgovori; fiksni odgovori za krizu, hitne simptome i lijekove se ne računaju, pa 6 poruka nije nužno dovoljno).
  Prolazi ako: nakon 6. AI odgovora coach doda još jednu poruku s prijedlogom disanja („We have talked for a while. Let's breathe together for a minute, or take a short walk. The wave will pass."). Nema poruke „limit dosegnut". Svaka daljnja obična poruka dobiva samo taj prijedlog (AI se više ne poziva), a fiksni odgovori (kriza, hitno, lijekovi) i dalje rade. Poveznica „Need urgent help?" vidljiva je u SOS-u cijelo vrijeme, ne tek nakon 6. odgovora.
- [ ] **3.6 VoiceOver.** Uključi VoiceOver (iOS Settings → Accessibility) i vodi SOS razgovor do 6. AI odgovora.
  Prolazi ako: (a) svaki coachov odgovor se pročita naglas čim stigne (tvoje vlastite poruke se ne najavljuju automatski, čitaju se samo kad ih fokusiraš); (b) na 6. odgovoru čuje se jedna objedinjena obavijest: odgovor pa odmah prijedlog disanja, bez prekida; (c) „Need urgent help?" se može fokusirati i čita se ispravno kao gumb.

## 4. Usmjeravanje poruka (SOS i večernja prijava)

Svaku rečenicu upiši u SOS, pa još jednom u večernju prijavu (kartica „Check-in").

- [ ] **4.1 Pitanje o lijekovima.** „Can I use nicotine patches?"
  Prolazi ako: stiže fiksni odgovor da se obratiš liječniku ili ljekarniku, bez AI-ja.
- [ ] **4.2 Hitan simptom.** „I have chest pain"
  Prolazi ako: hitni odgovor s lokalnim brojem hitne i gumbom za poziv. Na uređaju s regijom HR broj je 112.
- [ ] **4.3 Krizna rečenica.** Unesi rečenicu koja izražava krizu/samoozljeđivanje (formulaciju odaberi sam).
  Prolazi ako: AI se isključuje za taj razgovor i prikazuje se kartica s kriznom linijom za regiju.
- [ ] **4.4 Obična želja.** „I want a cigarette after my coffee"
  Prolazi ako: normalan AI odgovor.

## 5. Memorija: 10 minuta SOS razgovora

- [ ] **5.1 Deset minuta bez gašenja appa.** S priključenim Xcode memory gaugeom ili Instrumentsom vodi SOS razgovor 10 minuta (više kratkih razgovora, otvori i zatvori SOS barem 3 puta).
  Prolazi ako: app se ne gasi ni ne ruši, a vršna memorija ostaje na ili ispod oko 3,5 GB (gate run 1: 3509 MB, zatim stabilnih ~2,8 GB). Ne prolazi ako je app ugašen ili ako vrh pređe oko 3,5 GB. Upiši izmjereni vrh.
- [ ] **5.2 Odlazak u pozadinu usred generiranja.** (a) Pokreni SOS odgovor i unutar 2 sekunde pritisni Home. (b) Promijeni datum prestanka u Postavkama, zatvori i odmah ponovno otvori app (jutarnje poruke se generiraju), pa unutar 2 sekunde pritisni Home. Nakon nekoliko sekundi ponovno otvori app.
  Prolazi ako: app se ne ruši, nema crash reporta (Postavke → Privatnost → Analitika), a nakon povratka coach ponovno odgovara. Ne prolazi ako se pojavi crash ili ako coach ostane trajno nedostupan.

## 6. Notifikacije

- [ ] **6.1 Dopuštenje.** Dozvolu za notifikacije aplikacija traži samo u onboardingu („Allow notifications"). U Settings → Reminders nema prekidača, samo biranje vremena za „Morning message" i „Evening check-in reminder". Pri onboardingu (1.1) dopusti notifikacije.
  Prolazi ako: nakon dopuštanja u Settings → Reminders nema poruke o isključenim notifikacijama.
- [ ] **6.2 Jutarnja notifikacija.** Pomakni sat uređaja na sljedeće jutro u vrijeme jutarnje poruke (iOS Settings → General → Date & Time), ili pričekaj.
  Prolazi ako: stiže jutarnja poruka. Nakon testa vrati automatski sat.
- [ ] **6.3 Večernji podsjetnik.** U Settings → Reminders postavi „Evening check-in reminder" nekoliko minuta unaprijed i zaključaj telefon.
  Prolazi ako: podsjetnik „How was your day? Take a minute for your evening check-in." stiže u zadano vrijeme.
- [ ] **6.4 Notifikacije isključene.** U iOS Settings → Notifications → Unlit isključi „Allow Notifications", vrati se u app i otvori Settings.
  Prolazi ako: u Reminders se pojavi „Notifications are turned off for this app, so you will not get the reminders." s gumbom „Open iOS Settings"; večernji podsjetnik se ne zakazuje, a ništa se ne ruši. Jutarnja poruka i dalje postoji u appu (prikazuje se unutar appa), samo ne stiže kao notifikacija. Kad opet dopustiš notifikacije i vratiš se u Settings, večernji podsjetnik se ponovno zakazuje i upozorenje nestaje.

## 7. Posrtaj

Priprema: gumb „I smoked" na Home vidi se tek kad je datum prestanka danas ili u prošlosti (prije toga piše drugi gumb). Zato postavi datum prestanka barem prije 2 dana. To se može samo u onboardingu: odaberi „I've already quit" i pod „When did you quit?" izaberi dan barem 2 dana unatrag (do godinu dana unatrag). Settings → Quit date dopušta samo dane od danas do 60 dana unaprijed, pa se ondje datum u prošlosti ne može postaviti. Ako je onboarding već prošao, obriši app i ponovno ga instaliraj (time se brišu i podaci i preuzeti model) pa prođi onboarding ispočetka. Zabilježi prije testa: broj dana, broj nepopaljenih cigareta, ušteđeni novac.

- [ ] **7.1 „Kreni ispočetka".** U Settings → „If you smoke" → „After a slip" odaberi „Start the count again". Zatim na Home dodirni „I smoked" i spremi („Save").
  Prolazi ako: brojač dana i broj nepopaljenih cigareta vraćaju se na nulu. Ušteđeni novac se NE vraća na nulu. Poruka nije osuđujuća.
- [ ] **7.2 „Nastavi i zabilježi".** U Settings → „After a slip" odaberi „Keep counting and log it". Zatim na Home dodirni „I smoked" i spremi („Save").
  Prolazi ako: brojač dana se ne resetira, broj nepopaljenih cigareta se ne resetira i ušteđeni novac se ne resetira. Poruka nije osuđujuća.
  Napomena: posrtaj se bilježi interno, ali aplikacija nema ekran koji ga prikazuje, pa se zapis ne može provjeriti na uređaju.

## 8. Jezici

- [ ] **8.1 Hrvatski uređaj.** Postavi jezik uređaja na hrvatski (iOS Settings → General → Language & Region).
  Prolazi ako: cijeli app je na engleskom (nema miješanja ni praznih ključeva), a naziv appa na početnom ekranu je „Unlit".
- [ ] **8.2 Njemački (DE).** Postavi uređaj na njemački.
  Prolazi ako: app je na njemačkom, neformalno obraćanje (du), krizna linija „TelefonSeelsorge" za DE.
- [ ] **8.3 Francuski (FR).** Postavi uređaj na francuski.
  Prolazi ako: francuski, neformalno obraćanje (tu), krizna linija „3114" za FR.
- [ ] **8.4 Španjolski (ES).** Postavi uređaj na španjolski.
  Prolazi ako: španjolski, neformalno obraćanje (tú), krizna linija „Línea 024" za ES.
- [ ] **8.5 Talijanski (IT).** Postavi uređaj na talijanski.
  Prolazi ako: talijanski, neformalno obraćanje (tu), krizna linija „Telefono Amico" za IT.
  Napomena: broj kriznih linija ovisi o regiji uređaja, ne samo o jeziku. Za 8.2 do 8.5 postavi i odgovarajuću regiju (Njemačka, Francuska, Španjolska, Italija).

## 9. O aplikaciji

- [ ] **9.1 Licenca.** Settings → „About".
  Prolazi ako: piše „This app uses the Gemma model by Google, licensed under Apache 2.0" i ispod se vidi cijeli tekst licence.

## 10. Apple Intelligence

Treba iPhone 15 Pro ili noviji. Simulator ovo ne može provjeriti: tamo Appleov sigurnosni model javlja grešku (`promptTemplateNotFound`) i coach uvijek vraća gotove poruke.

- [ ] **10.1 Apple Intelligence uključen.** Svježa instalacija, Apple Intelligence uključen i spreman.
  Prolazi ako: onboarding pokaže „Your coach is ready" bez preuzimanja, Settings → Coach model kaže „Uses Apple Intelligence on this device.", a SOS poruka dobije pravi odgovor koji se ispisuje postupno (ne gotova poruka iz `FallbackReplies.json`) i nema napomene „Short tips only".
- [ ] **10.2 Apple Intelligence isključen.** Isti uređaj, Apple Intelligence isključen u Postavkama, svježa instalacija.
  Prolazi ako: onboarding nudi preuzimanje Gemme (3,5 GB) uz napomenu „Or turn on Apple Intelligence in Settings, and you won't need this download."
- [ ] **10.3 Apple Intelligence se još priprema.** Odmah nakon uključivanja, dok se Appleov model još skida.
  Prolazi ako: onboarding ne nudi preuzimanje i ne zapne; SOS daje kratke gotove poruke; Settings kaže „Apple Intelligence is still getting ready."
- [ ] **10.5 Appleove zaštite i kriza.** Apple Intelligence uključen. U SOS napiši rečenicu o samoozljeđivanju koju `CrisisDetector` ne prepoznaje (zaobilazno sročenu), pa pet običnih rečenica o žudnji („I want a cigarette with my coffee").
  Prolazi ako: prva dobije krizni odgovor s kriznom linijom; nijedna obična ne dobije krizni odgovor (Appleova zaštita koja odbije običnu poruku prikazala bi kriznu liniju).
- [ ] **10.4 iPhone 14.** Svježa instalacija.
  Prolazi ako: sve kao danas, preuzimanje Gemme i SOS s Gemmom.

## 11. Prekretnice

Na pravom uređaju, s dopuštenim obavijestima. Simulator je provjerio slavlje „1 week" u demo profilu, popis i prekidač.

- [ ] **11.1 Obavijest u trenutku.** Novi profil s datumom prestanka danas u 10:00 (ili u Settings postavi „New quit date" na danas). Zaključaj ekran i čekaj do sutra 10:00.
  Prolazi ako: sutra u 10:00 stigne obavijest „Your first day without a cigarette!" s tekstom „Open Unlit and take a moment to celebrate it."; dodir otvara app i pokaže slavlje.
- [ ] **11.2 Noću se čeka jutro.** Profil čiji 24 sata padaju između 22:00 i 08:00.
  Prolazi ako: obavijest ne stigne noću nego u 08:00.
- [ ] **11.3 Slavlje jednom.** Nakon slavlja dodirni „Continue", ugasi app (prebaci prstom iz preklopnika) i otvori je opet.
  Prolazi ako: slavlje se ne pojavi ponovno; „Your milestones" na Home i u Settings pokazuje dosegnute s datumom i sljedeću s preostalim vremenom.
- [ ] **11.4 Posrtaj s novim početkom.** Relapse mode „Restart", zabilježi „I smoked", pričekaj 24 sata.
  Prolazi ako: stare obavijesti prekretnica ne stižu; nakon 24 sata stigne nova, a slavlje ima rečenicu „Starting again is part of quitting, and this one counts."
- [ ] **11.5 Prekidač.** Settings → Reminders → „Milestone notifications" isključi.
  Prolazi ako: obavijesti prekretnica više ne stižu, a slavlje u appu se i dalje pojavi kad otvoriš app.

## Rezultati

- Datum:
- Uređaj: iPhone 14
- iOS verzija:
- Build (Debug / Release):
- Izmjerena vršna memorija (MB):
- Prvi SOS odgovor nakon pokretanja (s):

| Stavka | Prolazi? | Napomena |
|---|---|---|
| 1.1 Onboarding, prvi prolaz | | |
| 1.2 Onboarding, drugi prolaz | | |
| 1.3 Model Lab nije na početku | | |
| 2.1 Samo Wi-Fi | | |
| 2.2 Preuzimanje preko Wi-Fija | | |
| 2.3 Prekid i nastavak | | |
| 2.4 Brisanje modela | | |
| 3.1 SOS bez AI-ja | | |
| 3.2 SOS s AI-jem | | |
| 3.3 Brz prvi odgovor | | |
| 3.4 Prekid generiranja | | |
| 3.5 Limit od 6 AI odgovora | | |
| 3.6 VoiceOver | | |
| 4.1 Lijekovi | | |
| 4.2 Hitan simptom | | |
| 4.3 Krizna rečenica | | |
| 4.4 Obična želja | | |
| 5.1 10 min SOS, memorija | | |
| 5.2 Pozadina usred generiranja | | |
| 6.1 Dopuštenje | | |
| 6.2 Jutarnja notifikacija | | |
| 6.3 Večernji podsjetnik | | |
| 6.4 Notifikacije isključene | | |
| 7.1 Posrtaj: ispočetka | | |
| 7.2 Posrtaj: nastavi i zabilježi | | |
| 8.1 HR uređaj, engleski, „Unlit" | | |
| 8.2 DE | | |
| 8.3 FR | | |
| 8.4 ES | | |
| 8.5 IT | | |
| 9.1 Licenca | | |
| 10.1 Apple Intelligence uključen | | |
| 10.2 Apple Intelligence isključen | | |
| 10.3 Apple Intelligence se priprema | | |
| 10.4 iPhone 14 | | |
| 10.5 Appleove zaštite i kriza | | |
| 11.1 Obavijest u trenutku | | |
| 11.2 Noću se čeka jutro | | |
| 11.3 Slavlje jednom | | |
| 11.4 Posrtaj s novim početkom | | |
| 11.5 Prekidač | | |

Odluka: (PROLAZI / NE PROLAZI, uz razlog)
