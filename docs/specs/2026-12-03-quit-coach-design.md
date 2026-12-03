# Quit Coach — dizajn iOS appa za prestanak pušenja s lokalnim AI-jem

Datum: 2026-12-03 · Status: za odobrenje

## 1. Namjera i zašto

App za ljude koji su **odlučili prestati pušiti**. Radi kao osobni coach i podrška: svako jutro pošalje osobnu poruku, pomogne u trenutku žudnje i prati napredak. AI radi **lokalno na mobitelu**, bez interneta i servera. Razgovori o navikama i zdravlju nikad ne napuštaju uređaj, app nema trošak po korisniku i radi i bez signala, baš kad žudnja dođe.

Vlasnik ideje ima iPhone 14. App zato mora raditi na njemu, uključujući i AI.

**Izdanje:** najprije verzija za vlasnika (testiranje na njegovom iPhoneu 14), zatim **javno izdanje u App Storeu**. Kod se od početka piše tako da prođe App Store (vidi §8).

## 2. Ciljevi, ne-ciljevi, anti-ciljevi

**Ciljevi (v1)**
- Pri prvom otvaranju korisnik bira fazu: „već sam prestao/la“ ili „prestajem na datum X“. Unosi i koliko cigareta dnevno puši i koliko košta kutija.
- Korisnik upiše svoje razloge za prestanak, a AI ih koristi u porukama.
- Jutarnja notifikacija s osobnom porukom (dan, ušteđeni novac, razlog, činjenica o oporavku tijela).
- SOS gumb za trenutak žudnje: kratki razgovor s AI-jem i vođeno disanje.
- Večernji check-in u jednoj rečenici, na koji AI kratko odgovori.
- Napredak: dani bez cigarete, ušteđeni novac, nepopaljene cigarete, vremenska crta oporavka tijela.
- Pripremna faza (ako je odabran budući datum): odbrojavanje i bilježenje kad i zašto puši (okidači).
- Gumb „zapalio/la sam“, koji radi prema postavci brojača (§5).

**Ne-ciljevi (v1)**
- Jezici osim EN/DE/FR/ES/IT (vidi §3).
- Server, korisnički računi, sinkronizacija, oblak.
- Hibridni način s Appleovim AI-jem (v2, vidi §5).
- Android, zajednica, društvene funkcije.

**Anti-ciljevi (ako se ovo dogodi, app nije uspio, čak i ako tehnički radi)**
- AI predloži „samo jednu“ cigaretu ili umanji štetu pušenja.
- AI spomene bilo kakvu alternativu ili zamjenu (flasteri, žvakaće, vape, snus, nikotin u bilo kojem obliku).
- AI izmisli medicinsku tvrdnju ili brojku.
- App moralizira, posramljuje ili osuđuje nakon posrtaja.
- Podaci o korisniku napuste uređaj.

## 3. Ograničenja

- **Uređaji:** iOS 26+, od iPhonea 14 (6 GB RAM-a) nadalje.
- **Jezici:** engleski, njemački, francuski, španjolski i talijanski, za sučelje i za AI. Na uređaju s bilo kojim drugim jezikom (npr. hrvatskim) sve je na engleskom.
  - Test 2026-12-03: Gemma 4 E2B je prošao svih pet jezika.
  - Hrvatski i slovenski su testirani i ispušteni (hrvatski polovičan, slovenski nerazumljiv). Japanski i kineski su ispušteni.
- **Memorija:** Gemma 4 E2B (4-bit) na Macu je zauzela do ~2,9 GB. iPhone 14 aplikaciji obično daje ~3 GB, što je na granici (vidi §6).
- **Notifikacije:** lokalna notifikacija ne može pokrenuti AI u trenutku slanja, pa se poruke generiraju unaprijed (§5).
- **Medicinske činjenice** dolaze isključivo s fiksnog, provjerenog popisa u appu. AI ih ne smišlja, samo ih zaodjene u osobne riječi.

## 4. Pristupi koji su razmatrani

| Pristup | Za | Protiv | Odluka |
|---|---|---|---|
| **A) Jedan otvoreni model za sve** (preuzima se u appu) | Radi na iPhoneu 14, jedan model, isto ponašanje za sve | ~2 GB preuzimanje i za one koji imaju Appleov AI | **Odabrano za v1** |
| B) Hibrid: Appleov AI gdje postoji, inače otvoreni model | Novi iPhonei ne preuzimaju ništa | Dva modela, dvostruko ugađanje | **v2**, kad A proradi |
| C) Samo Appleov AI | Najjednostavnije | Ne radi na iPhoneu 14 | Odbačeno |
| AI u oblaku | Najbolja kvaliteta | Zdravstveni podaci na serveru, trošak po korisniku | Odbačeno |

**Izbor modela** (testirano 2026-12-03 na istim zadacima):
- **Gemma 4 E2B: odabran.** Točan, topao i kratak na EN/DE/FR/ES/IT, bez štetnih savjeta.
- Rezerva: **Qwen3.5 2B**, pristojan, ali ponekad zastrani.
- Odbačeni:
  - Llama 3.2 1B i Qwen3.5 0.8B: predlažu „samo jednu“.
  - Gemma 3 1B: ne odgovara na zadanom jeziku.
  - Qwen3 1.7B: slabiji od Qwen3.5 2B.
  - Gemma 4 E4B: s 5,2 GB ne stane u iPhone 14.

## 5. Odluke o tome kako se gradi

- **Arhitektura (odluka vlasnika):**
  - SwiftUI;
  - **async/await** za jednokratne poslove: AI generiranje (odgovor stiže kao `AsyncStream` tokena), čitanje i spremanje podataka, zakazivanje notifikacija;
  - **Combine** za tokove događaja koji traju (vlasnik ga želi naučiti, pa ga koristimo tamo gdje mu je prirodno mjesto):
    - napredak preuzimanja modela (`URLSession` + `Progress` publisher);
    - živi brojač na početnom ekranu (`Timer.publish`);
    - povratak appa u prvi plan → ponovno generiranje jutarnjih poruka (`NotificationCenter.publisher`);
    - promjene postavki → preračun napretka (`CurrentValueSubject` u servisu);
    - debounce unosa teksta u check-inu i SOS chatu;
  - granica: servisi izlažu publishere, a view modeli ih pretplaćuju i spajaju s async kodom. Svako mjesto gdje se Combine i async/await susreću ima kratak komentar u kodu koji objašnjava zašto je ondje baš taj alat;
  - MVVM: view modeli su `@Observable`, viewovi nemaju logiku;
  - **Coordinatori** vode navigaciju (onboarding, glavni tabovi, SOS, postavke); viewovi ne navigiraju sami.
- **SwiftData** za lokalno spremanje, iza servisnog sloja, tako da view modeli ne ovise izravno o SwiftDati.
- **MLX Swift** (`mlx-swift-lm`) za pokretanje modela na uređaju.
- **Preuzimanje modela:** app iz App Storea je mali. Model (~2 GB) se preuzima u pozadini, preko Wi-Fija, tijekom prvog podešavanja. Do kraja preuzimanja app radi bez AI-ja.
- **Generiranje unaprijed:** pri svakom otvaranju appa (i u pozadinskom osvježavanju kad iOS dopusti) AI pripremi jutarnje poruke za sljedećih 7 dana i zakaže ih kao lokalne notifikacije. Ako poruka nije spremna, šalje se predložak bez AI-ja. Kad se podaci promijene (npr. posrtaj), poruke se ponovno generiraju.
- **Brojač nakon posrtaja (postavka koju bira korisnik):**
  - *Kreni ispočetka* (zadano): brojač dana i nepopaljene cigarete vraćaju se na nulu.
  - *Nastavi i zabilježi*: posrtaj se upiše u dnevnik, brojač se ne briše.
  - **Ušteđeni novac se nikad ne briše.** U obje postavke ostaje ono što je ušteđeno i štednja se nastavlja.
  - Neovisno o postavci: korisnik može postaviti novi datum prestanka (povratak u pripremnu fazu), a coach nikad ne osuđuje.
- **Pravila za coacha:**
  - govori samo o prestanku pušenja, bez ikakvih alternativa ili zamjena za nikotin;
  - na pitanja o lijekovima ili ozbiljnim zdravstvenim tegobama kratko uputi na liječnika;
  - ako korisnik pokaže znakove depresije ili samoozljeđivanja, AI se isključuje i prikazuje se gotova poruka s brojem za krizne situacije za njegovu državu.
- **Sigurnosni sloj:** svaki AI odgovor prolazi provjeru prije prikaza:
  1. stroge upute modelu (gornja pravila, bez izmišljenih brojki, kratko, bez moraliziranja);
  2. filtar zabranjenih izraza po jeziku („just one“, „nur eine“, „juste une“, „solo una“, „sólo uno“, nazivi zamjena za nikotin…) i brojki kojih nema u ulaznim podacima;
  3. ako provjera padne, prikazuje se unaprijed napisan odgovor.
- **Rad bez AI-ja:** brojač, novac, napredak, disanje i predlošci uvijek rade.
- **Hibrid (v2):** AI je iza jednog sučelja (`CoachModel`), pa se kasnije može dodati Appleov `FoundationModels`. Appleov AI podržava svih 5 jezika iz v1.

## 6. Prvi korak izrade (gate)

Minimalni app koji preuzme Gemmu 4 E2B i generira odgovor **na stvarnom iPhoneu 14**.

**Kriteriji prolaska:**
- 20 uzastopnih generiranja bez gašenja appa zbog memorije;
- prva riječ u SOS-u za ≤ 3 s;
- ≥ 5 tokena/s;
- učitavanje modela za ≤ 10 s.

**Ako ne prođe:**
1. probati verziju samo za tekst (bez dijelova za slike i zvuk) i/ili entitlement `increased-memory-limit`;
2. zatim rezervu Qwen3.5 2B;
3. ako ni ona ne prođe, v1 izlazi bez AI-ja, a izbor modela se ponovno otvara.

## 7. Prepušteno graditelju

- Izgled ekrana i vizualni stil (čist, smiren, bez agresivnih boja).
- Popis činjenica o oporavku, iz javnih izvora (WHO, CDC, NHS), na svih 5 jezika.
- Tehnika disanja u SOS-u.
- Točan tekst uputa modelu, ugođen testiranjem.
- Detalji strukture podataka i podjela na module (unutar arhitekture iz §5).

## 8. Za App Store (nakon testiranja)

- **Licenca modela:** Gemma 4 je pod licencom Apache 2.0. Komercijalna upotreba je slobodna, bez naknade i bez prijave. Obveze: priložiti tekst licence i navesti da app koristi Gemmu (npr. u Postavke → O appu).
- Opis u App Storeu ne smije tvrditi da app liječi ili garantira prestanak.
- Privatnost: „Data Not Collected“ (ništa ne napušta uređaj).
- Tekstove na svih 5 jezika prije objave treba pregledati izvorni govornik.
