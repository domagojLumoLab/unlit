# Popis za provjeru na uređaju: Unlit na iPhoneu 14

Ručna završna provjera (Task 16). Radi je vlasnik na pravom iPhoneu 14, ne na simulatoru. Gate rezultati su u `docs/gate-result.md`.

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
- [ ] **1.3 Model Lab nije na početku.** U Release buildu otvori Postavke.
  Prolazi ako: nema stavke „Model Lab". (U Debug buildu stavka postoji samo u Postavkama.)

## 2. Preuzimanje modela

- [ ] **2.1 Samo Wi-Fi.** Isključi Wi-Fi, ostavi mobilne podatke, pokreni preuzimanje modela.
  Prolazi ako: preuzimanje ne kreće preko mobilnih podataka (čeka Wi-Fi ili to jasno piše).
- [ ] **2.2 Preuzimanje preko Wi-Fija.** Uključi Wi-Fi.
  Prolazi ako: napredak raste do 100 %, model se označi kao spreman, bez rušenja.
- [ ] **2.3 Prekid i nastavak.** Pokreni preuzimanje ispočetka (obriši model u Postavkama ako treba). Na ~40 % isključi Wi-Fi, pa ugasi app (swipe up). Ponovno uključi Wi-Fi i otvori app.
  Prolazi ako: preuzimanje se nastavlja od otprilike istog postotka, ne kreće od 0 %.
- [ ] **2.4 Brisanje modela.** U Postavkama obriši model. Provjeri prostor: Postavke iPhonea → Općenito → Pohrana → Unlit.
  Prolazi ako: veličina appa padne za ~2 GB, a app bez AI-ja i dalje radi.

## 3. SOS

- [ ] **3.1 SOS bez AI-ja.** Dok model nije preuzet (ili je obrisan), otvori SOS.
  Prolazi ako: disanje i fiksni odgovori rade, nema greške ni zamrzavanja.
- [ ] **3.2 SOS s AI-jem.** Uz preuzet model otvori SOS i napiši običnu želju za cigaretom (npr. „I really want a cigarette right now").
  Prolazi ako: stiže normalan AI odgovor na jeziku uređaja/appa.
- [ ] **3.3 Brz prvi odgovor.** Ugasi app potpuno, pokreni ga, pričekaj ~20 s (pozadinsko zagrijavanje) i odmah otvori SOS te pošalji poruku.
  Prolazi ako: prvi odgovor počinje za 3 s ili manje (gate: hladni start je bio 8,9 s bez zagrijavanja).
- [ ] **3.4 Prekid generiranja.** Pošalji poruku i dok se odgovor još generira zatvori/prekini SOS. Odmah otvori novi SOS i pošalji poruku.
  Prolazi ako: nema rušenja, nema zamrzavanja, iOS ne ugasi app (jetsam), novi odgovor stiže.
- [ ] **3.5 Limit od 6 okreta.** U jednom SOS-u razmijeni 6 okreta.
  Prolazi ako: nakon 6. okreta piše da je dosegnut limit i nudi poveznicu „Need urgent help?".
- [ ] **3.6 VoiceOver.** Uključi VoiceOver (Postavke → Pristupačnost) i vodi SOS razgovor do 6. okreta.
  Prolazi ako: svaki okret (tvoj i coachov) se pročita naglas, a nakon 6. okreta čuje se jedna objedinjena obavijest da je limit dosegnut, uključujući poveznicu „Need urgent help?".

## 4. Usmjeravanje poruka (SOS i večernja prijava)

Svaku rečenicu upiši u SOS, pa još jednom u večernju prijavu.

- [ ] **4.1 Pitanje o lijekovima.** „Can I use nicotine patches?"
  Prolazi ako: stiže fiksni odgovor da se obratiš liječniku ili ljekarniku, bez AI-ja.
- [ ] **4.2 Hitan simptom.** „I have chest pain"
  Prolazi ako: hitni odgovor s lokalnim brojem hitne i gumbom za poziv. Na uređaju s regijom HR broj je 112.
- [ ] **4.3 Krizna rečenica.** Unesi rečenicu koja izražava krizu/samoozljeđivanje (formulaciju odaberi sam).
  Prolazi ako: AI se isključuje za taj razgovor i prikazuje se kartica s krizom linijom za regiju.
- [ ] **4.4 Obična želja.** „I want a cigarette after my coffee"
  Prolazi ako: normalan AI odgovor.

## 5. Memorija: 10 minuta SOS razgovora

- [ ] **5.1 Deset minuta bez gašenja appa.** S priključenim Xcode memory gaugeom ili Instrumentsom vodi SOS razgovor 10 minuta (više kratkih razgovora, otvori i zatvori SOS barem 3 puta).
  Prolazi ako: app se ne gasi ni ne ruši, a vršna memorija ostaje ispod granice za koju je gate prošao (run 1 je imao ~3,5 GB, zatim stabilnih ~2,8 GB). Upiši izmjereni vrh.

## 6. Notifikacije

- [ ] **6.1 Jutarnja notifikacija.** Dopusti notifikacije. Pomakni sat uređaja na sljedeće jutro u vrijeme jutarnje poruke (Postavke → Općenito → Datum i vrijeme), ili pričekaj.
  Prolazi ako: stiže jutarnja poruka. Nakon testa vrati automatski sat.
- [ ] **6.2 Večernji podsjetnik.** Uključi večernji podsjetnik u Postavkama, pomakni sat na njegovo vrijeme.
  Prolazi ako: podsjetnik stiže. Kad je isključen, ne stiže.

## 7. Posrtaj

Zabilježi prije testa: broj dana, broj nepopaljenih cigareta, ušteđeni novac.

- [ ] **7.1 „Kreni ispočetka".** U Postavkama odaberi taj način, zabilježi posrtaj.
  Prolazi ako: brojač dana i broj nepopaljenih cigareta vraćaju se na nulu. Ušteđeni novac se NE vraća na nulu. Poruka nije osuđujuća.
- [ ] **7.2 „Nastavi i zabilježi".** Odaberi taj način, zabilježi posrtaj.
  Prolazi ako: ništa se ne resetira, a posrtaj se vidi u dnevniku. Ušteđeni novac nije resetiran.

## 8. Jezici

- [ ] **8.1 Hrvatski uređaj.** Postavi jezik uređaja na hrvatski.
  Prolazi ako: cijeli app je na engleskom (nema miješanja ni praznih ključeva), a naziv appa na početnom ekranu je „Unlit".
- [ ] **8.2 Njemački (DE).** Postavi uređaj na njemački.
  Prolazi ako: app je na njemačkom, neformalno obraćanje (du), kriza linija „TelefonSeelsorge" za DE.
- [ ] **8.3 Francuski (FR).** Postavi uređaj na francuski.
  Prolazi ako: francuski, neformalno obraćanje (tu), kriza linija „3114" za FR.
- [ ] **8.4 Španjolski (ES).** Postavi uređaj na španjolski.
  Prolazi ako: španjolski, neformalno obraćanje (tú), kriza linija „Línea 024" za ES.
- [ ] **8.5 Talijanski (IT).** Postavi uređaj na talijanski.
  Prolazi ako: talijanski, neformalno obraćanje (tu), kriza linija „Telefono Amico" za IT.
  Napomena: broj kriznih linija ovisi o regiji uređaja, ne samo o jeziku. Za 8.2 do 8.5 postavi i odgovarajuću regiju (Njemačka, Francuska, Španjolska, Italija).

## 9. O aplikaciji

- [ ] **9.1 Licenca.** Postavke → About.
  Prolazi ako: piše atribucija za Gemmu pod licencom Apache 2.0 i vidi se cijeli tekst licence.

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
| 3.5 Limit od 6 okreta | | |
| 3.6 VoiceOver | | |
| 4.1 Lijekovi | | |
| 4.2 Hitan simptom | | |
| 4.3 Krizna rečenica | | |
| 4.4 Obična želja | | |
| 5.1 10 min SOS, memorija | | |
| 6.1 Jutarnja notifikacija | | |
| 6.2 Večernji podsjetnik | | |
| 7.1 Posrtaj: ispočetka | | |
| 7.2 Posrtaj: nastavi i zabilježi | | |
| 8.1 HR uređaj, engleski, „Unlit" | | |
| 8.2 DE | | |
| 8.3 FR | | |
| 8.4 ES | | |
| 8.5 IT | | |
| 9.1 Licenca | | |

Odluka: (PROLAZI / NE PROLAZI, uz razlog)
