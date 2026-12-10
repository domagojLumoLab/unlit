# App Store Connect: što upisati

Redoslijed kojim se ide kroz App Store Connect. Tekstovi za listing su na engleskom (primarni jezik). DE/FR/ES/IT lokalizacije listinga treba dodati nakon pregleda izvornih govornika (vidi `open-items.md`).

## 1. Prije svega (Business)
- Potpisati **Paid Applications Agreement** i upisati bankovne i porezne podatke. Bez toga pretplate ne rade ni u TestFlightu.

## 2. Nova aplikacija (Apps › +)
| Polje | Vrijednost |
|---|---|
| Platform | iOS |
| Name | `Unlit: Quit Smoking` (19/30) |
| Primary language | English (U.S.) |
| Bundle ID | `com.lumolab.unlit` |
| SKU | `unlit-ios-1` |
| User access | Full access |

## 3. App Information
| Polje | Vrijednost |
|---|---|
| Subtitle | `Private coach for cravings` (26/30) |
| Category | Primary: **Health & Fitness**, Secondary: **Lifestyle** |
| Content rights | Ne sadrži sadržaj trećih strana za koji trebaju prava (Gemma je Apache 2.0, navedeno u About) |
| Age rating | Odgovori ispod |
| Privacy Policy URL | `https://domagojlumolab.github.io/unlit/privacy.html` |

**Age rating upitnik.** Na sva pitanja odgovori „None“ ili „No“, osim:
- *Alcohol, Tobacco, or Drug Use or References* → **Infrequent/Mild**. Aplikacija stalno spominje cigarete, ali bez promoviranja.
- *Medical/Treatment Information* → **Infrequent/Mild**. Daje savjete o žudnji i zdravstvene prekretnice, ali ne i medicinske savjete.
- *Unrestricted web access* → No. Linkovi samo otvaraju Safari.

Očekivana ocjena je 12+ ili 17+, ovisno o novom Appleovom upitniku. Obje su u redu.

## 4. Pretplate (Monetization › Subscriptions)
- Grupa: **Unlit Pro**
- `com.lumolab.unlit.pro.monthly`: 1 mjesec, 2,99 €, uvodna ponuda **Free, 1 week**
- `com.lumolab.unlit.pro.yearly`: 1 godina, 19,99 €, uvodna ponuda **Free, 1 week**
- Za svaki proizvod treba Display Name, Description i review screenshot (screenshot paywalla):
  - Monthly: name `Unlit Pro Monthly`, description `The private AI coach, billed monthly.`
  - Yearly: name `Unlit Pro Yearly`, description `The private AI coach, billed yearly.`
- Trajanje uvodne ponude mora biti točno 1 tjedan, jer paywall to piše fiksno.

## 4a. Lifetime (Monetization › In-App Purchases)
- **+** › tip **Non-Consumable**
- Reference Name `Unlit Pro Lifetime`, Product ID `com.lumolab.unlit.pro.lifetime` (točno ovaj, app ga traži po ID-u)
- Cijena: **39,99 €** (Price Schedule, bazna zemlja Hrvatska ili Njemačka; ostale zemlje Apple preračuna)
- Display Name `Unlit Pro Lifetime`, description `The private AI coach, paid once.`
- Review screenshot: isti screenshot paywalla (vidi se i "Lifetime" red)
- Family Sharing: isključeno, kao i kod pretplata

## 5. App Privacy
- Data collection: **No, we do not collect data from this app.**
- Rezultat na stranici: „Data Not Collected“.
- Zašto je to točno: nema analitike, računa ni servera. Skidanje modela s Hugging Facea ne šalje podatke o korisniku. E-mail koji korisnik sam pošalje ne ulazi u kategoriju „collected by the app“.

## 6. Verzija 1.0 (iOS App › 1.0 Prepare for Submission)

**Promotional Text** (do 170 znakova, može se mijenjati bez nove verzije):
```
A calm, private companion for quitting smoking. Ride out cravings with breathing and a coach that runs entirely on your iPhone.
```

**Description:**
```
Unlit helps you quit smoking one day at a time, with a coach that lives on your iPhone instead of in the cloud.

WHEN A CRAVING HITS
Open SOS. Breathe along with a short guided exercise, play a calming three-minute puzzle, or tell the coach what's going on. Tap a ready-made message like "I'm stressed" or "I'm out and everyone is smoking" when you don't feel like typing.

PRIVATE BY DESIGN
The coach runs entirely on your iPhone, using Apple Intelligence or a model downloaded once. What you tell it never leaves your phone. Unlit has no account, no ads and no tracking. Your progress and check-ins are stored only on your device.

SEE HOW FAR YOU'VE COME
- Smoke-free time, money saved and cigarettes not smoked
- Health milestones, from 24 hours to one year
- A celebration when you reach each one

A LITTLE SUPPORT EVERY DAY
- A short morning note with a tip for the moments you usually want to smoke
- An evening check-in to look back on the day
- Your own reasons to quit, brought back on harder days

IF YOU SLIP
A slip is part of quitting. Choose whether your counter starts again or keeps going. Your savings are kept either way.

FREE, WITH AN OPTIONAL PRO
Everything above is free: your progress, milestones and medals, SOS breathing and the puzzle, check-ins and reminders. Unlit Pro adds the private AI coach: talk a craving through in SOS, get a personal reply to your check-ins, and morning messages written for your day.

Unlit Pro is a subscription with a 1-week free trial: €2.99 per month or €19.99 per year. Or pay once, €39.99, and keep Pro for good. Payment is charged to your Apple ID when you confirm the purchase after the trial. The subscription renews automatically unless you cancel at least 24 hours before the end of the current period. Manage or cancel it in your Apple ID settings.

Terms of Use: https://www.apple.com/legal/internet-services/itunes/dev/stdeula/
Privacy Policy: https://domagojlumolab.github.io/unlit/privacy.html

Unlit is not medical advice and does not replace a doctor. If you have a health concern or take medication, ask a doctor or pharmacist.
```

**Keywords** (do 100 znakova, bez razmaka nakon zareza, bez riječi iz imena):
```
stop,cigarette,craving,nicotine,tracker,smoke free,habit,health,coach,breathing,quit day,vape
```
Napomena: „nicotine“ je u keywordima u redu. U samoj aplikaciji se ne spominje, jer filtar ne dopušta savjete o zamjenama.

| Polje | Vrijednost |
|---|---|
| Support URL | `https://domagojlumolab.github.io/unlit/support.html` |
| Marketing URL | `https://domagojlumolab.github.io/unlit/` |
| Copyright | `2026 Lumo Lab` |
| Version | `1.0` |

**Screenshots.** Obavezni su 6.9" (1320×2868 ili 1290×2796). Prijedlog za 6 ekrana:
1. Uvodni ekran „Quit smoking. Privately.“ (glavna poruka: sve ostaje na iPhoneu)
2. Home: 12 dana, ušteda, savjet dana
3. SOS: disanje i gotove poruke
4. SOS: razgovor s coachem
5. Proslava prekretnice („A whole week without a cigarette!“)
6. Postavke: „Everything stays on this iPhone“

Mogu ih snimiti sa simulatora iPhone 17 Pro Max uz demo podatke (`-UnlitDemo`).

## 7. App Review Information
- Sign-in required: **No**
- Contact: tvoje ime, telefon, `domagoj@lumo-lab.com`
- **Notes** (zalijepiti):
```
Unlit has no account and is free to use. Unlit Pro (the on-device AI coach) is an optional subscription with a 1-week free trial: it is offered once during onboarding ("Not now" skips it) and anytime in Settings › Unlit Pro. It is also sold as a one-time lifetime purchase (non-consumable). Please use a sandbox account to start the trial or buy it.

The AI coach runs fully on device. On devices with Apple Intelligence enabled it uses the Foundation Models framework. On other devices it offers a one-time download of an open model (Gemma, Apache 2.0) from Hugging Face over Wi-Fi; until then it uses built-in template replies, so every feature can be reviewed without the download.

Safety: messages that suggest a crisis or urgent symptoms get a fixed reply with a local crisis line or emergency number, and the AI is not used for them. The app gives no medical advice and refers medication questions to a doctor or pharmacist.
```

## 8. Build
- U Xcodeu: Product › Archive, pa Distribute App › App Store Connect.
- Kad build prođe obradu, odabrati ga u verziji 1.0.
- Export compliance: već je riješeno, jer `project.yml` postavlja `ITSAppUsesNonExemptEncryption = NO` (aplikacija koristi samo standardni HTTPS). App Store Connect zato to više neće pitati.
- Prvo TestFlight (interno), proći `device-checklist.md`, tek onda Submit for Review.
