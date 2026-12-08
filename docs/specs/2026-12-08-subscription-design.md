# Unlit Pro — dizajn pretplate

Datum: 2026-12-08 · Status: za odobrenje

## 1. Namjera i zašto

Unlit treba zarađivati. Vlasnik je odabrao model u kojem se nakon besplatnog probnog razdoblja zaključa cijeli app, jer to donosi najviše prihoda. Iznimka je pomoć u krizi. AI radi na mobitelu, pa nema troška po korisniku. Pretplata zato ne mora pokrivati server, nego vrijednost appa.

## 2. Ciljevi, ne-ciljevi, anti-ciljevi

**Ciljevi**
- Probno razdoblje od 7 dana, zatim **2,99 € mjesečno** ili **19,99 € godišnje**.
- Kad pretplata nije aktivna, zaključano je sve osim pomoći u krizi i broja hitne službe.
- Statistika ostaje Appleova (App Store Connect → Subscriptions i Analytics). Oznaka privatnosti ostaje **„Data Not Collected“**.

**Ne-ciljevi**
- RevenueCat ili bilo koji drugi SDK i server. Može se dodati kasnije.
- Android, promo kodovi, ponude za povratak korisnika, A/B testiranje paywalla.
- Doživotna kupnja.

**Anti-ciljevi (neuspjeh i ako tehnički radi)**
- Osoba u krizi naiđe na paywall bez broja krizne linije ili hitne službe.
- Korisnik plati AI coacha na mobitelu na kojem AI ne radi (4 GB RAM).
- Naplata koja nije jasno najavljena (iznos, kad počinje, kako otkazati). Zbog toga Apple odbija app.

## 3. Pristupi

| Pristup | Za | Protiv |
|---|---|---|
| **A. StoreKit 2, Appleovo probno razdoblje** (odabrano) | Apple vodi probno razdoblje, podsjetnik i pravo na njega. Ne može se zaobići brisanjem appa. Nema servera. | Za početak probnog razdoblja treba potvrditi pretplatu (Apple ID), što neke ljude odbija. |
| B. Probno razdoblje koje mjeri app, bez kartice | Lakši početak. | Bez servera se resetira ponovnom instalacijom appa. Dva sustava za održavanje. |
| C. RevenueCat | Statistika uživo, mijenjanje paywalla bez updatea. | Podaci izlaze s uređaja, nestaje „Data Not Collected“. Vlasnik ga je odbio. |

Vlasnik je odabrao StoreKit 2. Probno razdoblje se zato vodi kao Appleova **uvodna ponuda** (pristup A).

## 4. Odluke

**Proizvodi (App Store Connect, jedna grupa pretplata „Unlit Pro“)**
- `com.lumolab.unlit.pro.monthly`: 2,99 € mjesečno, uvodna ponuda 1 tjedan besplatno.
- `com.lumolab.unlit.pro.yearly`: 19,99 € godišnje, uvodna ponuda 1 tjedan besplatno.
- Cijene u drugim zemljama određuje Apple. App uvijek prikazuje cijenu koju dobije od StoreKita, nikad ne piše iznos u kodu.

**Gdje je paywall**
- **U onboardingu**, nakon koraka s okidačima, a prije obavijesti i preuzimanja modela. Model od 2 GB skida se tek kad je pretplata (ili probno razdoblje) aktivna.
- **Kao zaključani ekran preko cijelog appa** kad pretplata istekne ili se otkaže. Podaci ostaju sačuvani, pa se nakon ponovne pretplate sve nastavlja.

**Što paywall uvijek ima**
- Obje cijene, dobivene od StoreKita, i tekst o probnom razdoblju („7 dana besplatno, zatim X“), ako korisnik ima pravo na njega.
- „Vrati kupnje“ (Restore), te poveznice na uvjete korištenja (Appleov standardni EULA) i na pravila privatnosti.
- Gumb **„Trebaš pomoć odmah?“**, koji otvara postojeće kartice krizne linije i hitne službe. Kartice se prikazuju bez pretplate i bez interneta.
- Popis onoga što dobiješ. Na mobitelu bez dovoljno memorije za AI (vidi `MemoryGatedCoachModel`) popis ne spominje AI coacha.

**Kad je zaključano**
- Jutarnje i večernje obavijesti se brišu i ne zakazuju. Kad se pretplata vrati, zakazuju se ponovno.
- Model se ne učitava i ne preuzima.

**Kad se pretplata smatra aktivnom**
- Aktivno probno razdoblje ili pretplata, uključujući Appleovo dodatno razdoblje za plaćanje (billing grace period).
- Provjera radi i bez interneta, jer StoreKit čuva zadnje stanje na uređaju.
- Promjene stižu odmah (`Transaction.updates`), npr. otkazivanje ili obnova na drugom uređaju.

**Postavke**
- „Upravljaj pretplatom“ otvara Appleov ekran za upravljanje pretplatom.
- Uz to ide i „Vrati kupnje“.

**Testiranje**
- StoreKit konfiguracijska datoteka (`.storekit`) za lokalno testiranje u Xcodeu i simulatoru, bez App Store Connecta.
- Logika zaključavanja ide kroz protokol s lažnom implementacijom u unit testovima.

**Jezici**
- Svi tekstovi paywalla na EN/DE/FR/ES/IT, neformalno obraćanje. Dodaju se na popis za pregled izvornih govornika.

## 5. Što mora napraviti vlasnik (ne može se iz koda)
- U App Store Connectu potpisati **Paid Applications Agreement**, upisati bankovne i porezne podatke.
- Napraviti grupu i dva proizvoda s gornjim ID-jevima, cijenama i uvodnom ponudom.
- Objaviti **pravila privatnosti** na javnom URL-u (npr. jednostavna stranica). Taj URL ide u App Store Connect i na paywall.
- U opisu za App Store navesti cijene i probno razdoblje.

## 6. Prepušteno onome tko gradi
- Izgled paywalla, u stilu postojećeg onboardinga. Novi dizajn appa je poseban projekt nakon ovoga.
- Točna struktura koda (servis za pretplatu, koordinatori), prema postojećim obrascima (MVVM + koordinatori, Combine samo za dugotrajne tokove).
