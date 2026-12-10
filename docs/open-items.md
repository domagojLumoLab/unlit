# Otvorene stavke (stanje 2026-12-04)

Kod v1 je gotov i pregledan. Ovo je ono što ostaje.

## Vlasnik, prije testa na uređaju
- [ ] Proći [device-checklist.md](device-checklist.md) na iPhoneu 14 i upisati rezultate.
- [ ] Potvrditi ton coacha u [prompt-eval-owner-review.md](prompt-eval-owner-review.md).

## Prije App Storea
- [ ] **Pretplata (Unlit Pro), App Store Connect:**
  - Potpisati Paid Applications Agreement, upisati bankovne i porezne podatke.
  - Napraviti grupu pretplata „Unlit Pro“ i dva proizvoda: `com.lumolab.unlit.pro.monthly` (2,99 € mjesečno) i `com.lumolab.unlit.pro.yearly` (19,99 € godišnje). Svaki dobiva uvodnu ponudu od 1 tjedna besplatno.
  - **Web stranice (privacy, support):** u `site/`, objavljuje ih `.github/workflows/pages.yml`. Jednom: na GitHubu Settings › Pages › Source: GitHub Actions, pa push. Ako je repo privatan, Pages traži plaćeni GitHub plan (ili javni repo samo za stranice). Provjeriti da se otvaraju `https://domagojlumolab.github.io/unlit/privacy.html` i `support.html`, i iste URL-ove upisati u App Store Connect (Privacy Policy URL, Support URL).
  - U opisu za App Store navesti cijene, probno razdoblje i automatsko obnavljanje.
  - Uvodna ponuda mora biti točno **1 tjedan**: paywall piše „1 tjedan besplatno“ i ne čita trajanje iz StoreKita.
  - Poznate sitnice: model se ne pauzira ako preuzimanje traje u trenutku zaključavanja (nastavi se skidati); „Vrati kupnje“ na paywallu ne kaže ništa kad ne nađe pretplatu (u Postavkama kaže).
  - Lokalno testiranje: Xcode → Run koristi `Unlit/Unlit.storekit`, pa se kupnja može isprobati bez App Store Connecta. Na TestFlightu se koristi sandbox račun.
- [ ] **Pregled izvornih govornika** (DE/FR/ES/IT). To obuhvaća sve tekstove, rodno neutralne preformulacije i popise kriznih, hitnih i medicinskih izraza u `Unlit/Content/SafetyTerms.json`, te jutarnje savjete i izazove u `Unlit/Content/DailyTips.json` i tekstove paywalla i pretplate.
- [ ] Provjeriti nazive kriznih linija FR 3114 i ES 024 (`Unlit/Content/CrisisLines.json`).
- [ ] **Pravna provjera licenci:**
  - Dvije MLX datoteke prilagođavaju tuđi kod, a nemaju napomenu o licenci: `mlx/io/load.cpp` (supervised-lda) i `backend/cpu/simd/math.h` (fastermath/Cephes).
  - Ponovno provjeriti popis biblioteka na Release buildu za uređaj. Isključeni su swift-syntax, swift-asn1, xgrammar i BoringSSL, jer nemaju simbola u Debug buildu.
- [ ] Opis za App Store ne smije tvrditi da app liječi ili jamči prestanak. U privatnosti treba stajati „Data Not Collected“.

## Odluke proizvoda
- [ ] **Dnevnik posrtaja nema ekran.** U načinu „Keep counting and log it“ posrtaj se sprema, ali se nigdje ne prikazuje. Prijedlog je da ekran dođe u v1.1.

## Poznata ograničenja
Sva su prihvaćena, jer greška ide na sigurnu stranu ili je rijetka.
- Kriza razdvojena u dvije poruke: ne hvata se ako je druga poruka samo nastavak tipa „da“ ili „ok“.
- Prepoznavanje se temelji na popisima izraza, pa formulacije izvan popisa idu modelu. Model ima zabranu izmišljanja medicinskih tvrdnji, a filtar odgovora blokira zamjene za nikotin.
- **Lažne uzbune (krizna kartica ili broj hitne bez stvarne potrebe):**
  - „Non voglio svegliarmi presto“, „No quiero despertar y tener prisa“, „Ich will nicht aufwachen ohne Kaffee“ dobivaju kriznu karticu.
  - „I feel faint from hunger“ i „without a single cigarette“ dobivaju broj hitne službe.
  - Na francuskom, španjolskom i talijanskom „ne mogu disati bez cigarete“ dobiva broj hitne službe.
- Pitanja o pomagalima bez „?“ na talijanskom, španjolskom i francuskom ponekad ne idu na uputu liječniku. Filtar odgovora i dalje ne dopušta modelu da spomene zamjenu.
- Kad se app vrlo brzo prebaci u pozadinu i natrag, model se ne zagrije ponovno, pa prvi odgovor može biti sporiji.
- Preuzimanje modela ne radi dok je app u pozadini. Nastavlja se kad se app otvori ili kad se vrati Wi-Fi.
