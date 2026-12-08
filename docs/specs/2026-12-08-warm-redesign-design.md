# Unlit: topli redizajn, dizajn

Datum: 2026-12-08 · Status: za odobrenje

## 1. Namjera i zašto

Vlasnik kaže da app izgleda „pre standardno i šturo, ko da radi neki student aplikaciju“. Gotovo sve je standardni iOS izgled. Jedina vlastita boja je tirkizna (`OnboardingStyle.accent`), a ekrani nemaju zajednički stil. Cilj je da app izgleda kao pravi, dovršen proizvod s vlastitim karakterom.

Karakter je **miran i topao**: kao dobar dnevnik ili Calm. To odgovara i trenutku u kojem se app otvara: ujutro, navečer i usred jake želje za cigaretom. Tada mir pomaže više od sportskog ili razigranog izgleda.

## 2. Ciljevi, ne-ciljevi, anti-ciljevi

**Ciljevi**
- Jedan zajednički stil (boje, slova, kartice, gumbi, razmaci) na jednom mjestu u kodu.
- Svi ekrani prebačeni na taj stil: onboarding (svi koraci), paywall, Početna (uključujući pripremu, oporavak tijela i list za posrtaj), večernja provjera, SOS (disanje i chat), Postavke (s O appu i licencama), kartice krizne linije i hitne službe.
- Svijetla i tamna verzija. App prati postavku mobitela.

**Ne-ciljevi**
- Novi tekstovi, nove funkcije ili promjena toka ekrana. Mijenja se samo izgled.
- Ikona appa, ilustracije, prilagođeni fontovi koji se ugrađuju u app.
- Model Lab (samo DEBUG, ostaje kakav je).

**Anti-ciljevi (neuspjeh i ako tehnički radi)**
- Tekst koji se slabo čita: premali kontrast na krem ili tamnoj pozadini, ili izgled koji se raspadne s većim slovima (Dynamic Type).
- Kartice krizne linije i hitne službe koje izgube hitnost i stope se s ostatkom kao „još jedna lijepa kartica“.
- Neki ekrani u novom stilu, a neki u starom, kad posao završi.

## 3. Ograničenja

- iOS 26+, SwiftUI, postojeći obrazac MVVM s koordinatorima. View modeli dobivaju samo vrijednosti za prikaz (npr. udio puta do sljedeće prekretnice), bez nove logike i bez novog teksta. *(Odluka graditelja.)*
- Bez novih biblioteka (Swift Package).
- Samo sistemski fontovi: SF Pro za tekst i „New York“ (`.serif` dizajn) za istaknute brojeve i citate. Oboje je već na mobitelu.
- Svi tekstovi i ključevi u `Localizable.xcstrings` ostaju isti, pa `LocalizationTests` mora prolaziti bez izmjena.
- Kontrast teksta barem WCAG AA (4,5:1 za običan tekst, 3:1 za veliki), u svijetloj i tamnoj verziji.
- Dynamic Type do najvećih veličina pristupačnosti: ništa se ne odreže i ne preklapa (može se prelomiti ili ići jedno ispod drugoga).
- Reduce Motion poštuje se kao i sada (disanje u SOS-u).

## 4. Pristupi

| Pristup | Za | Protiv |
|---|---|---|
| **1. Prvo zajednički stil, pa ekran po ekran** (odabrano) | Dosljedan izgled. Promjena na jednom mjestu. Novi ekrani (npr. Appleov AI) odmah u stilu. | Prvi vidljiv rezultat malo kasnije. |
| 2. Svaki ekran posebno, boje izravno u ekranu | Početna vidljiva brže | Ekrani se razilaze, svaka promjena boje u 10 datoteka. |
| 3. Vanjska UI biblioteka | Gotove komponente | Tuđi kod, generički izgled. Odbačeno. |

Vlasnik je odabrao pristup 1.

## 5. Odluke

**Smjer:** A, „Mirno i toplo“, odabran između tri prijedloga (mockupi u `.superpowers/brainstorm/`). **Tamni način:** app prati mobitel. Tamna verzija je topla smeđe-siva, ne crna.

**Boje** (polazne vrijednosti iz odobrenog mockupa. Graditelj ih smije pomaknuti da prođu kontrast, ali karakter mora ostati isti.)

| Uloga | Svijetlo | Tamno |
|---|---|---|
| Pozadina | `#F6F1E9` krem | `#1E1B17` |
| Kartica | `#FFFDF8` | `#2A2621` |
| Mala kartica (statistika) | `#E7EFE9` kadulja, blijedo | `#23302B` |
| Glavna boja (brojevi, glavni gumb) | `#2F5D50` tamna kadulja | `#9CCBB6` |
| Tekst na glavnom gumbu | bijela | `#14231D` |
| Glavni tekst | `#2B2A26` | `#EFE8DC` |
| Sporedni tekst | `#5C574D` | `#BDB4A4` |
| Oznake (mala velika slova) | `#9A9284` | `#8C8475` |
| Topli naglasak (uspjesi, prekretnice, napredak) | `#C98A5B` terakota | ista ili malo svjetlija |
| Podloga trake napretka | `#E3DDD2` | `#3A352E` |

- Terakota je samo za uspjehe i prekretnice: traka napretka, dosegnuta prekretnica oporavka, novi dan bez cigarete. Nije za obične gumbe.
- Hitnost (krizna linija, hitna služba) zadržava jasno drugačiji, upozoravajući ton. Trenutno je crvena. Smije biti toplija nijansa crvene, ali mora se odmah razlikovati od kadulje i terakote.

**Slova**
- Istaknuti brojevi (dani bez cigarete, ušteda, nepopušene cigarete) i citati (jutarnja poruka, razlozi) koriste serifni font New York.
- Sav ostali tekst koristi SF Pro.
- Oznake iznad kartica pišu se malim velikim slovima s razmakom, npr. „THIS MORNING“. To je samo stil prikaza, tekst u katalogu se ne mijenja.
- Sve veličine idu kroz Dynamic Type stilove, bez fiksnih brojeva.

**Oblik**
- Kartice: zaobljenje oko 22 pt, bez okvira, jedva vidljiva sjena ili bez nje.
- Gumbi: glavni gumb je pun, kadulja, zaobljenje oko 20 pt, visok barem 50 pt. Sporedni gumbi su tekstualni ili obrubljeni.
- Razmaci po ljestvici (npr. 4 / 8 / 12 / 16 / 24 / 32). Bočni razmak ekrana kao u mockupu.

**Liquid Glass (iOS 26):** sistemski elementi (tab bar, navigacijska traka, alatna traka tipkovnice) ostaju sistemski. Ne bojimo ih ručno, osim tinta u glavnu boju.

**Ekrani:** svaki postojeći ekran dobiva pozadinu, kartice, slova i gumbe iz stila. Raspored Početne prati mockup A:
- bez pozdrava „Good morning“ iz mockupa: to bi bio novi tekst *(odluka graditelja)*;
- veliki broj dana;
- dvije male kartice (ušteda i nepopušene cigarete);
- kartica jutarnje poruke;
- kartica sljedeće prekretnice s terakota trakom napretka (udio vremena od prošle do sljedeće prekretnice računa view model);
- gumb za krizu pri dnu.

**Gumbi i hitnost** *(odluke graditelja)*
- SOS gumb na Početnoj, gumb „I smoked“ i krug disanja su kadulja (glavna boja), kao u odobrenom mockupu. To su mirne radnje, ne alarm.
- Upozoravajući ton (topla crvena) dobiva samo kartica hitne službe, kao što je i sada jedino ona crvena. Kartica krizne linije ostaje kartica iz stila s glavnim gumbom u kadulji. Obje moraju i dalje biti jasno vidljive.
- Tirkizna `OnboardingStyle.accent` se ukida. Glavna boja (kadulja, svijetla ili tamna) postaje tint za cijeli app: tab bar, navigaciju, onboarding.

Raspored ostalih ekrana ostaje kakav je, samo u novom stilu.

**Postavke i popisi:** Postavke, O appu, Licence i list za posrtaj ostaju sistemski popisi (Form/List). Dovoljno je da dobiju pozadinu, pozadinu redaka i boje iz stila; ne grade se ručno kao kartice. *(Odluka graditelja.)*

**Mockupi:** mjerodavan je `dark-mode.html` u `.superpowers/brainstorm/` (svijetla i tamna verzija). Tablica boja u ovom dokumentu ima prednost pred mockupom. Bočni razmak ekrana je oko 20 pt. *(Odluka graditelja.)*

## 6. Kako znamo da je gotovo

- Svaki ekran iz §2 ima snimku zaslona u simulatoru, u svijetlom i tamnom načinu, i odgovara stilu.
- Nema preostalih izravnih boja i fontova u ekranima. Sve dolazi iz zajedničkog stila, osim namjernih iznimki zapisanih uz kod.
- Kontrast i Dynamic Type (najveća veličina) provjereni na Početnoj, SOS-u i paywallu.
- Svi postojeći testovi prolaze.

## 7. Prepušteno graditelju

- Kako je stil napisan u kodu: asset katalog s bojama za svijetlo i tamno ili boje u Swiftu. Isto vrijedi za imena tipova i datoteka i za to kako se dijeli s postojećim `OnboardingStyle`.
- Točne nijanse unutar karaktera, radi kontrasta.
- Redoslijed prebacivanja ekrana, ali s Početnom i onboardingom prvima, jer ih se najviše vidi.
- Male animacije prijelaza, ako ne smetaju Reduce Motionu.
