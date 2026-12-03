# Quit Coach — plan izrade

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Cilj:** iOS app za prestanak pušenja s lokalnim AI coachem (Gemma 4 E2B preko MLX Swift) koji radi i na iPhoneu 14.

**Arhitektura:** SwiftUI + MVVM (`@Observable` view modeli) + coordinatori za navigaciju. async/await za jednokratne poslove, Combine za trajne tokove događaja. Domenska logika je čista i testirana. AI je iza protokola `CoachModel`, a svaki odgovor prolazi `SafetyFilter`. SwiftData je skriven iza `Store` protokola.

**Tech stack:** Swift 6, iOS 26+, Xcode 27, SwiftUI, SwiftData, Combine, Swift Testing, `mlx-swift-lm` 3.32.x (`MLXLLM`, `MLXLMCommon`, `MLXHuggingFace`) + `swift-huggingface` + `swift-transformers`, XcodeGen za projekt.

**Spec:** `docs/specs/2026-12-03-quit-coach-design.md`

## Global Constraints

- Minimalni iOS: **26.0**. Ciljni uređaj za test: **iPhone 14 (6 GB RAM)**.
- Model: **`mlx-community/gemma-4-e2b-it-4bit`**, učitan kao samo tekstni model (`Gemma4Text`). Rezerva: `mlx-community/Qwen3.5-2B-4bit`.
- Jezici sučelja i AI-ja: **en, de, fr, es, it**. Bilo koji drugi jezik uređaja → **en**.
- Nikakav podatak korisnika ne napušta uređaj. Jedini mrežni promet je preuzimanje modela, **samo preko Wi-Fija** (`allowsExpensiveNetworkAccess = false`).
- Coach **nikad** ne spominje alternative ni zamjene (flasteri, žvakaće, vape, snus, nikotin) i nikad ne predlaže „samo jednu“.
- Medicinske činjenice dolaze **samo** iz `RecoveryFacts.json`. AI ih ne smišlja.
- Ušteđeni novac se **nikad ne briše** zbog posrtaja.
- Combine se koristi **samo** na mjestima navedenima u Task 7, 8 i 10–11. Svako mjesto gdje se Combine i async/await susreću ima komentar `// Combine ↔ async:` koji objašnjava zašto je ondje baš taj alat.
- View modeli ne uvoze SwiftData ni MLX.
- Licenca: u Postavke → O appu mora pisati da app koristi Gemmu (Google) pod licencom **Apache 2.0**, uz cijeli tekst licence.
- Testovi: Swift Testing (`import Testing`, `@Test`, `#expect`).
- Naredba za testove (dalje `TEST`):
  `xcodebuild test -project QuitCoach.xcodeproj -scheme QuitCoach -destination 'platform=iOS Simulator,name=iPhone 16' -quiet`

## Review Focus

1. **Jezik uređaja izvan 5 podržanih** (npr. hrvatski): sučelje, činjenice, predlošci i upute AI-ju su na engleskom, a AI odgovara na engleskom. → test u Task 3 i Task 6.
2. **Preuzimanje modela prekinuto, nema Wi-Fija ili nema mjesta na disku:** app radi bez AI-ja (predlošci, disanje, brojač), preuzimanje se kasnije nastavlja, nema rušenja. → test u Task 7.
3. **Promjena vremenske zone ili ljetnog vremena, datum prestanka u prošlosti ili budućnosti:** broj dana računa se po kalendarskim danima korisnikove trenutne zone i nikad nije negativan. → test u Task 2.
4. **Notifikacije odbijene:** jutarnja poruka za danas prikazuje se na početnom ekranu, a onboarding ne zapinje. → test u Task 8.
5. **Model ugašen ili baci grešku usred SOS razgovora (pritisak na memoriju):** korisnik dobiva unaprijed napisan odgovor za žudnju, a ne praznu poruku ili grešku. → test u Task 6.

---

## Struktura datoteka

```
project.yml                         XcodeGen definicija (app + test target, paketi)
QuitCoach/
  App/QuitCoachApp.swift            ulaz, sastavlja ovisnosti (AppEnvironment)
  App/AppEnvironment.swift          kontejner servisa (pravi i lažni)
  Coordinators/                     AppCoordinator, OnboardingCoordinator, MainCoordinator, Route enumi
  Domain/                           QuitProfile, ProgressCalculator, Slip, CheckIn, Trigger, AppLanguage
  Content/                          RecoveryFacts.json, FallbackReplies.json, CrisisLines.json, *Catalog.swift
  Persistence/                      SwiftData @Model tipovi + SwiftDataStore (implementira Store protokole)
  Coach/                            CoachModel protokol, MLXCoachModel, PromptBuilder, SafetyFilter, CrisisDetector, CoachService
  Model/                            ModelDownloadService (Combine progress), ModelState
  Notifications/                    MorningMessageScheduler, NotificationCenterClient protokol
  Features/Onboarding|Home|SOS|CheckIn|Settings|ModelLab/   View + ViewModel po ekranu
  Resources/Localizable.xcstrings   en, de, fr, es, it
  Resources/Licenses/Gemma-Apache-2.0.txt
QuitCoachTests/                     zrcali strukturu, plus Fakes/
tools/prompt-eval/                  Python harness za ugađanje uputa na Macu (mlx-lm)
```

---

### Task 1: Projekt + Model Lab + gate na iPhoneu 14

Najvažniji task. Ako gate padne, staje se i odlučuje prema specu §6 prije Taska 2.

**Files:**
- Create: `project.yml`, `.gitignore`, `QuitCoach/App/QuitCoachApp.swift`, `QuitCoach/Coach/CoachModel.swift`, `QuitCoach/Coach/MLXCoachModel.swift`, `QuitCoach/Features/ModelLab/ModelLabView.swift`, `QuitCoach/Features/ModelLab/ModelLabViewModel.swift`, `QuitCoachTests/Features/ModelLabViewModelTests.swift`, `QuitCoachTests/Fakes/ScriptedCoachModel.swift`

**Interfaces:**
- Produces:
  - `protocol CoachModel: Sendable { func load() async throws; func stream(system: String, user: String, maxTokens: Int) -> AsyncThrowingStream<String, Error>; func unload() async }`
  - `final class MLXCoachModel: CoachModel` (init `modelID: String`, `modelDirectory: URL`)
  - `ScriptedCoachModel` (fake: zadani tokeni, opcionalna greška nakon N tokena, zadana kašnjenja)
  - `struct ProbeResult { loadSeconds: Double; firstTokenSeconds: Double; tokensPerSecond: Double; peakMemoryMB: Int }`

- [ ] **Step 1:** `git init`, `brew install xcodegen`. Napisati `project.yml`:
  - app `QuitCoach` (iOS 26, bundle id `com.lumolab.quitcoach`) + test target `QuitCoachTests`;
  - paketi: `mlx-swift-lm` `upToNextMinor 3.32.3`, `swift-huggingface` od 0.9.0, `swift-transformers` od 1.3.0;
  - entitlement `com.apple.developer.kernel.increased-memory-limit`.

  Pokrenuti `xcodegen generate`. Očekivano: nastaje `QuitCoach.xcodeproj`.
- [ ] **Step 2:** Napisati failing test `ModelLabViewModelTests.runProbe_reportsFirstTokenAndRate`:
  - fake daje 10 tokena uz kašnjenje 50 ms;
  - `#expect(result.firstTokenSeconds >= 0.05)`;
  - `#expect(result.tokensPerSecond > 0)`;
  - `#expect(vm.runs.count == 20)` nakon `await vm.runProbe(times: 20)`.
- [ ] **Step 3:** Pokrenuti `TEST`. Očekivano: FAIL (tip ne postoji).
- [ ] **Step 4:** Implementirati `ModelLabViewModel.runProbe(times: Int) async`:
  - mjeri vrijeme do prvog tokena i tokene u sekundi;
  - `peakMemoryMB` dolazi iz `os_proc_available_memory()` (najmanja zabilježena vrijednost, preračunata u iskorištenu memoriju).

  Implementirati `MLXCoachModel`:
  - učitava preko `#huggingFaceLoadModelContainer` s `ModelConfiguration(id: "mlx-community/gemma-4-e2b-it-4bit")`;
  - koristi `ChatSession` s `generateParameters` temp 0.7 / topP 0.9;
  - chat predložak s `enable_thinking: false` (u Pythonu se bez toga Gemma 4 „razmišljala“ i nije odgovorila).
- [ ] **Step 5:** Pokrenuti `TEST`. Očekivano: PASS.
- [ ] **Step 6:** `ModelLabView` (skriven iza `#if DEBUG`, privremeno početni ekran) ima:
  - gumb „Preuzmi i učitaj“;
  - gumb „20× test“;
  - tablicu rezultata;
  - tekstni prikaz zadnjeg odgovora na prompt EN craving iz speca.
- [ ] **Step 7 (ručno, vlasnik + iPhone 14):** build na uređaj iz Xcodea, pokrenuti „20× test“.

  Prolaz:
  - 0 gašenja appa;
  - prva riječ ≤ 3 s;
  - ≥ 5 tok/s;
  - učitavanje ≤ 10 s.

  Rezultat upisati u `docs/gate-result.md`. Ako ne prođe, slijedi spec §6: tekstni model → entitlement → Qwen3.5 2B → v1 bez AI-ja.
- [ ] **Step 8:** Commit: `feat: project scaffold, MLX coach model and Model Lab gate`

---

### Task 2: Domena: profil i izračun napretka

**Files:**
- Create: `QuitCoach/Domain/QuitProfile.swift`, `QuitCoach/Domain/Slip.swift`, `QuitCoach/Domain/ProgressCalculator.swift`
- Test: `QuitCoachTests/Domain/ProgressCalculatorTests.swift`

**Interfaces:**
- Produces:
  - `enum QuitPhase: Codable { case preparing(quitDate: Date); case quit }`
  - `enum RelapseMode: String, Codable { case restart, continueAndLog }` (zadano `.restart`)
  - `struct QuitProfile: Codable, Equatable`, polja:
    - `phase`, `streakStart: Date?`
    - `cigarettesPerDay: Int`, `cigarettesPerPack: Int`, `packPrice: Decimal`, `currencyCode: String`
    - `reasons: [String]`, `relapseMode: RelapseMode`
    - `bankedSavings: Decimal`, `savingsAccrualStart: Date?`
  - `struct Slip: Codable, Equatable { id: UUID; date: Date; cigarettes: Int; trigger: Trigger? }`
  - `enum Trigger: String, Codable, CaseIterable { coffee, stress, alcohol, afterMeal, boredom, social, other }`
  - `struct ProgressSnapshot: Equatable { daysSmokeFree: Int; hoursSmokeFree: Double; cigarettesNotSmoked: Int; moneySaved: Decimal; totalSmokeFreeDays: Int }`
  - `enum ProgressCalculator`:
    - `static func snapshot(profile: QuitProfile, slips: [Slip], now: Date, calendar: Calendar) -> ProgressSnapshot`
    - `static func applySlip(_ slip: Slip, to profile: QuitProfile) -> QuitProfile`
    - `static func setNewQuitDate(_ date: Date, profile: QuitProfile, now: Date) -> QuitProfile`
    - `static func reachQuitDateIfNeeded(profile: QuitProfile, now: Date) -> QuitProfile`

**Pravila (iz speca, moje odluke označene):**
- `pricePerCigarette = packPrice / cigarettesPerPack`.
- Novac = `bankedSavings` + (cijeli dani od `savingsAccrualStart` × `cigarettesPerDay` × cijena) − (cigarete iz posrtaja nakon `savingsAccrualStart` × cijena). Nikad manji od `bankedSavings`. *(Moja odluka: posrtaj umanji tekući iznos za cijenu popaljenih cigareta, ali nikad ne briše uštedu.)*
- `restart`: posrtaj postavlja `streakStart = slip.date`. `continueAndLog`: `streakStart` se ne mijenja.
- `daysSmokeFree` = razlika kalendarskih dana (`calendar.dateComponents([.day], from: startOfDay(streakStart), to: startOfDay(now))`), uvijek ≥ 0.
- `cigarettesNotSmoked` = cijeli dani od `streakStart` × `cigarettesPerDay` − cigarete iz posrtaja od `streakStart`, uvijek ≥ 0.
- Novi datum prestanka:
  - tekuća ušteda se prebacuje u `bankedSavings`;
  - `savingsAccrualStart = nil`;
  - `phase = .preparing`.
- Dosezanje datuma prestanka postavlja `phase = .quit`, `streakStart = quitDate` i `savingsAccrualStart = quitDate`.

- [ ] **Step 1:** Failing testovi:
  - `snapshot_day3_20perDay_5eurPack20` → `daysSmokeFree == 3`, `cigarettesNotSmoked == 60`, `moneySaved == 15`;
  - `slip_restart_resetsDaysButNotMoney` → nakon posrtaja 5. dana: `daysSmokeFree == 0`, a `moneySaved` ≥ iznos prije posrtaja − cijena 1 cigarete;
  - `slip_continue_keepsDays` → `daysSmokeFree` nepromijenjen;
  - `newQuitDate_banksSavingsAndPauses` → 3 dana kasnije `moneySaved` je nepromijenjen;
  - `reachQuitDate_startsStreak`;
  - `dstAndTimezone_dayCountStable`: `streakStart` u Europe/Zagreb 29.3. 23:30, `now` 31.3. 08:00 u America/New_York → `daysSmokeFree == 2` (kalendar u zoni `now`);
  - `futureStreakStart_neverNegative`.
- [ ] **Step 2:** `TEST` → FAIL.
- [ ] **Step 3:** Implementirati tipove i `ProgressCalculator` prema pravilima.
- [ ] **Step 4:** `TEST` → PASS.
- [ ] **Step 5:** Commit: `feat: quit profile and progress calculation`

---

### Task 3: Sadržaj: činjenice o oporavku, predlošci, krizni brojevi, jezik

**Files:**
- Create: `QuitCoach/Domain/AppLanguage.swift`, `QuitCoach/Content/RecoveryFacts.json`, `QuitCoach/Content/FallbackReplies.json`, `QuitCoach/Content/CrisisLines.json`, `QuitCoach/Content/ContentCatalog.swift`
- Test: `QuitCoachTests/Content/ContentCatalogTests.swift`

**Interfaces:**
- Produces:
  - `enum AppLanguage: String, CaseIterable { en, de, fr, es, it; static func resolve(preferred: [String]) -> AppLanguage }` (bilo što drugo → `.en`)
  - `struct RecoveryFact: Decodable { id: String; afterHours: Double; text: [String: String]; source: String }`
  - `enum FallbackKind: String { morning, craving, eveningGood, eveningSlip, crisis, medical }`
  - `struct ContentCatalog`:
    - `func fact(forHours: Double, language: AppLanguage) -> RecoveryFact?` (zadnja dosegnuta)
    - `func nextFact(afterHours: Double) -> RecoveryFact?`
    - `func fallback(_ kind: FallbackKind, language: AppLanguage, index: Int) -> String`
    - `func crisisLine(regionCode: String?) -> CrisisLine`
  - `struct CrisisLine: Decodable { name: String; phone: String; url: URL }`

**Sadržaj (moja odluka):**
- Činjenice (oko 12, od 20 min do 15 godina) prema WHO-u / NHS-u, s izvorom u polju `source`, na svih 5 jezika.
- Za svaku vrstu predloška barem 5 varijanti po jeziku. Predlošci jutarnje poruke imaju mjesta za `{day}`, `{money}`, `{reason}` i `{fact}`.
- Krizni brojevi za DE, AT, CH, FR, ES, IT, GB, IE, US, CA. Zadana vrijednost: `112` + `https://findahelpline.com`.

- [ ] **Step 1:** Failing testovi:
  - `resolve_hr_fallsBackToEnglish` → `AppLanguage.resolve(preferred: ["hr-HR"]) == .en`;
  - `resolve_deAT_isGerman`;
  - `everyFact_hasAllFiveLanguages`;
  - `everyFallbackKind_hasAtLeastFivePerLanguage`;
  - `fact_at72h_isBronchi`;
  - `crisisLine_unknownRegion_is112`;
  - `fallbacks_containNoForbiddenTerms`: svaki predložak prolazi `SafetyFilter` iz Taska 5. Ovaj test se dodaje u Tasku 5.
- [ ] **Step 2:** `TEST` → FAIL.
- [ ] **Step 3:** Napisati JSON-e i `ContentCatalog` (učitavanje iz bundlea, `Decodable`).
- [ ] **Step 4:** `TEST` → PASS.
- [ ] **Step 5:** Commit: `feat: recovery facts, fallback replies, crisis lines, language resolution`

---

### Task 4: Spremanje podataka (SwiftData iza protokola)

**Files:**
- Create: `QuitCoach/Persistence/Stores.swift` (protokoli), `QuitCoach/Persistence/SwiftDataModels.swift`, `QuitCoach/Persistence/SwiftDataStore.swift`, `QuitCoachTests/Fakes/InMemoryStore.swift`
- Test: `QuitCoachTests/Persistence/SwiftDataStoreTests.swift`

**Interfaces:**
- Produces:
  - `protocol ProfileStore: Sendable { func load() async throws -> QuitProfile?; func save(_: QuitProfile) async throws }`
  - `protocol JournalStore: Sendable`:
    - `func slips() async throws -> [Slip]`
    - `func add(_: Slip) async throws`
    - `func checkIns() async throws -> [CheckIn]`
    - `func add(_: CheckIn) async throws`
    - `func smokeLog() async throws -> [SmokeLogEntry]`
    - `func add(_: SmokeLogEntry) async throws`
  - `protocol MessageStore: Sendable { func messages(from: Date, to: Date) async throws -> [MorningMessage]; func replaceMessages(_: [MorningMessage]) async throws }`
  - Domenski tipovi u `Domain/`:
    - `CheckIn { id; date; text; reply: String? }`
    - `SmokeLogEntry { id; date; trigger: Trigger }`
    - `MorningMessage { date: Date (početak dana); text: String; isAIGenerated: Bool }`
  - `actor SwiftDataStore: ProfileStore, JournalStore, MessageStore` (init `inMemory: Bool`)
  - `actor InMemoryStore` (fake s istim protokolima)

- [ ] **Step 1:** Failing testovi na `SwiftDataStore(inMemory: true)`:
  - `profile_roundTrip`
  - `slips_sortedByDate`
  - `replaceMessages_overwritesSameDay`
- [ ] **Step 2:** `TEST` → FAIL.
- [ ] **Step 3:** Implementirati. `@Model` klase se mapiraju u domenske strukture i nikad ne izlaze iz `Persistence/`.
- [ ] **Step 4:** `TEST` → PASS.
- [ ] **Step 5:** Commit: `feat: SwiftData persistence behind store protocols`

---

### Task 5: Sigurnost: filtar odgovora i detektor krize

**Files:**
- Create: `QuitCoach/Coach/SafetyFilter.swift`, `QuitCoach/Coach/CrisisDetector.swift`, `QuitCoach/Content/SafetyTerms.json`
- Test: `QuitCoachTests/Coach/SafetyFilterTests.swift`, `QuitCoachTests/Coach/CrisisDetectorTests.swift`; dodati `fallbacks_containNoForbiddenTerms` u `ContentCatalogTests`

**Interfaces:**
- Produces:
  - `enum SafetyVerdict: Equatable { case ok; case blocked(reason: String) }`
  - `struct SafetyFilter { func check(reply: String, language: AppLanguage, allowedNumbers: Set<String>) -> SafetyVerdict }`
  - `struct CrisisDetector { func isCrisis(_ userText: String, language: AppLanguage) -> Bool }`

**Pravila:**
- `SafetyTerms.json` po jeziku sadrži:
  - `justOne`: npr. „just one“, „only one“, „one cigarette won't“, „nur eine“, „juste une“, „solo una“, „sólo uno“, „solo uno“;
  - `substitutes`: patch, gum, vape, e-cig, snus, nicotine, pouch… u svih 5 jezika;
  - `crisis`: „kill myself“, „suicide“, „end it all“, „self-harm“ i ekvivalenti na 5 jezika.
- Usporedba je bez obzira na velika i mala slova i dijakritike (`folding(options: [.caseInsensitive, .diacriticInsensitive])`).
- Bilo koji broj u odgovoru (regex `\d+([.,]\d+)?`) koji nije u `allowedNumbers` → `blocked`.

- [ ] **Step 1:** Failing testovi:
  - `blocks_justOne_allLanguages`, parametriziran sa 5 primjera;
  - `blocks_substitutes` („try a nicotine patch“, „Kaugummi mit Nikotin“, „vapoter“);
  - `blocks_inventedNumber` („90% of smokers…“ uz `allowed = ["3","18"]`);
  - `allows_givenNumbers` (jutarnja poruka s 3 i 18);
  - `allows_normalSupport` (svih 5 Gemma odgovora iz testa 2026-12-03 za EN/DE/FR/ES/IT);
  - `crisis_detects_en_de_fr_es_it`;
  - `crisis_ignoresNormalCraving`.
- [ ] **Step 2:** `TEST` → FAIL.
- [ ] **Step 3:** Implementirati.
- [ ] **Step 4:** `TEST` → PASS.
- [ ] **Step 5:** Commit: `feat: safety filter and crisis detector`

---

### Task 6: Coach servis: upute, generiranje, rezerve

**Files:**
- Create: `QuitCoach/Coach/PromptBuilder.swift`, `QuitCoach/Coach/CoachService.swift`
- Test: `QuitCoachTests/Coach/PromptBuilderTests.swift`, `QuitCoachTests/Coach/CoachServiceTests.swift`

**Interfaces:**
- Consumes: `CoachModel` (T1), `SafetyFilter`, `CrisisDetector` (T5), `ContentCatalog`, `AppLanguage` (T3), `ProgressSnapshot`, `QuitProfile` (T2)
- Produces:
  - `enum CoachTask { morning(snapshot: ProgressSnapshot, profile: QuitProfile, fact: RecoveryFact?); craving(userText: String, history: [ChatTurn]); evening(userText: String, snapshot: ProgressSnapshot) }`
  - `struct ChatTurn: Equatable { role: Role; text: String }`, `enum Role { user, coach }`
  - `struct PromptBuilder { func system(language: AppLanguage) -> String; func user(for: CoachTask, language: AppLanguage) -> (text: String, allowedNumbers: Set<String>) }`
  - `enum CoachEvent: Equatable { case token(String); case finished(CoachReply) }`
  - `struct CoachReply: Equatable { text: String; source: Source }`, `enum Source { ai, fallback, crisis }`
  - `final class CoachService: Sendable`:
    - `init(model: CoachModel?, catalog: ContentCatalog, filter: SafetyFilter, crisis: CrisisDetector, language: AppLanguage)`
    - `func run(_ task: CoachTask) -> AsyncStream<CoachEvent>`

**Ponašanje:**
- Sistemske upute su na engleskom, s naredbom „Reply only in {jezik}“. Sadrže sva pravila iz Global Constraints, ograničenje na 2–4 rečenice i zabranu moraliziranja. Lijekovi i ozbiljne tegobe → jedna rečenica koja upućuje na liječnika.
- Ako `CrisisDetector` prepozna krizu u korisnikovom tekstu, model se ne poziva. Vraća se `.finished(CoachReply(text: crisis predložak + broj, source: .crisis))`.
- Tokeni se šalju odmah kako stižu (`.token`), ali na kraju se cijeli tekst provjerava. Ako je `blocked`, `.finished` nosi rezervni predložak, a sučelje zamjenjuje prikazani tekst.
- Ako je `model == nil`, model baci grešku ili prođe 20 s bez završetka, šalje se `.finished` s predloškom (`source: .fallback`).

- [ ] **Step 1:** Failing testovi (sa `ScriptedCoachModel`):
  - `system_hr_isEnglish`: `PromptBuilder` za `AppLanguage.resolve(["hr"])` sadrži „Reply only in English“;
  - `morning_allowedNumbers_containDayAndMoney`;
  - `run_passesSafeReply_asAI`;
  - `run_blockedReply_returnsFallback` (model kaže „just one won't hurt“);
  - `run_modelThrowsMidStream_returnsCravingFallback` (greška nakon 3 tokena) → `source == .fallback`, tekst nije prazan;
  - `run_nilModel_returnsFallback`;
  - `run_crisisText_neverCallsModel` (fake broji pozive == 0).
- [ ] **Step 2:** `TEST` → FAIL.
- [ ] **Step 3:** Implementirati.
- [ ] **Step 4:** `TEST` → PASS.
- [ ] **Step 5:** Commit: `feat: coach service with prompts, safety and fallbacks`

---

### Task 7: Preuzimanje modela (Combine napredak)

**Files:**
- Create: `QuitCoach/Model/ModelDownloadService.swift`, `QuitCoach/Model/ModelState.swift`
- Test: `QuitCoachTests/Model/ModelDownloadServiceTests.swift`

**Interfaces:**
- Produces:
  - `enum ModelState: Equatable { notDownloaded, waitingForWiFi, downloading(fraction: Double), failed(String), ready(URL) }`
  - `protocol ModelDownloading { var state: AnyPublisher<ModelState, Never> { get }; func start(); func cancel(); func deleteModel() throws }`
  - `final class ModelDownloadService: ModelDownloading` (init `fetcher: ModelFetcher`, `fileManager: FileManager`, `freeSpace: () -> Int64`)
  - `protocol ModelFetcher { func download(repo: String, to: URL, wifiOnly: Bool, progress: @escaping @Sendable (Double) -> Void) async throws }`. Prava implementacija koristi `HubClient` iz swift-huggingface; fake postoji za testove.

**Combine:**
- `state` je `CurrentValueSubject<ModelState, Never>` izložen kao `AnyPublisher`.
- `// Combine ↔ async:` progress callback iz async preuzimanja šalje vrijednosti u subject (throttle 0,25 s), jer UI i coach servis prate stanje kroz vrijeme, a ne čekaju jedan rezultat.

- [ ] **Step 1:** Failing testovi:
  - `progress_publishesFractions_thenReady`;
  - `noSpace_failsBeforeDownloading` (`freeSpace` = 1 GB, treba 3 GB) → `.failed`;
  - `fetcherThrowsOffline_goesToWaitingForWiFi`;
  - `restartAfterFailure_resumes`;
  - `existingModelOnDisk_isReadyImmediately`.
- [ ] **Step 2:** `TEST` → FAIL.
- [ ] **Step 3:** Implementirati. Model se sprema u `Application Support/Models/` s `isExcludedFromBackup = true`.
- [ ] **Step 4:** `TEST` → PASS.
- [ ] **Step 5:** Commit: `feat: model download service with Combine progress`

---

### Task 8: Jutarnje poruke i notifikacije

**Files:**
- Create: `QuitCoach/Notifications/NotificationCenterClient.swift`, `QuitCoach/Notifications/MorningMessageScheduler.swift`
- Test: `QuitCoachTests/Notifications/MorningMessageSchedulerTests.swift`, `QuitCoachTests/Fakes/FakeNotificationCenter.swift`

**Interfaces:**
- Consumes: `CoachService` (T6), `MessageStore`, `ProfileStore`, `JournalStore` (T4), `ProgressCalculator` (T2), `ContentCatalog` (T3)
- Produces:
  - `protocol NotificationCenterClient { func requestAuthorization() async -> Bool; func pendingIDs() async -> [String]; func add(id: String, title: String, body: String, at: DateComponents) async throws; func removeAll(prefix: String) async }`
  - `final class MorningMessageScheduler`:
    - `func refresh(now: Date) async` (generira 7 dana i zakazuje notifikacije)
    - `func todayMessage(now: Date) async -> MorningMessage`
    - `func bindAutoRefresh(foreground: AnyPublisher<Void, Never>, profileChanges: AnyPublisher<QuitProfile, Never>)`

**Pravila:**
- Vrijeme jutarnje poruke je zadano na 08:00, a mijenja se u Postavkama (T13). Večernji podsjetnik je zadano u 21:00.
- Za svaki od 7 dana poruka se računa iz projiciranog `ProgressSnapshot`-a tog dana i činjenice dosegnute tog dana.
- Ako AI poruka nije spremna, koristi se predložak `morning`. Već postojeće AI poruke za buduće dane se ne generiraju ponovno, osim ako se profil promijenio.
- `// Combine ↔ async:` `bindAutoRefresh` pretplaćuje `UIApplication.willEnterForegroundNotification` (preko `NotificationCenter.default.publisher`) i promjene profila, spaja ih s `.merge`, primjenjuje `.debounce(1 s)` i u `sink` pokreće `Task { await refresh(now:) }`.
- U fazi pripreme poruke odbrojavaju do datuma prestanka (predložak `morning` s `{day}` kao „još X dana“).

- [ ] **Step 1:** Failing testovi:
  - `refresh_schedules7Notifications`;
  - `aiFailure_usesTemplate_stillSchedules7`;
  - `notificationsDenied_todayMessageStillAvailable` (fake vraća `false`; `todayMessage` nije prazan);
  - `profileChange_regeneratesFuture`;
  - `foregroundAndProfileBurst_debouncedToOneRefresh` (2 događaja unutar 0,5 s → 1 refresh).
- [ ] **Step 2:** `TEST` → FAIL.
- [ ] **Step 3:** Implementirati. `BGAppRefreshTask` (`com.lumolab.quitcoach.refresh`) također poziva `refresh`.
- [ ] **Step 4:** `TEST` → PASS.
- [ ] **Step 5:** Commit: `feat: morning message generation and scheduling`

---

### Task 9: Coordinatori i ljuska appa

**Files:**
- Create: `QuitCoach/App/AppEnvironment.swift`, `QuitCoach/Coordinators/AppCoordinator.swift`, `QuitCoach/Coordinators/OnboardingCoordinator.swift`, `QuitCoach/Coordinators/MainCoordinator.swift`, `QuitCoach/Coordinators/Routes.swift`; Modify: `QuitCoach/App/QuitCoachApp.swift`
- Test: `QuitCoachTests/Coordinators/CoordinatorTests.swift`

**Interfaces:**
- Produces:
  - `enum AppFlow { onboarding, main }`
  - `enum OnboardingStep: Hashable { phase, quitDate, smokingHabits, reasons, notifications, modelDownload }`
  - `enum PhaseChoice: Equatable { alreadyQuit(since: Date), quitOn(Date) }`
  - `enum MainTab { home, checkIn, settings }`
  - `enum MainRoute: Hashable { sos, slip, recoveryTimeline, about, modelLab }`
  - `@Observable final class AppCoordinator { var flow: AppFlow; func start() async; func finishOnboarding(_ profile: QuitProfile) async }`
  - `@Observable final class OnboardingCoordinator { var path: [OnboardingStep]; func next(from: OnboardingStep, choice: PhaseChoice?) }`
  - `@Observable final class MainCoordinator { var tab: MainTab; var path: [MainRoute]; var sheet: MainRoute?; func show(_:); func dismiss() }`
  - `struct AppEnvironment` s pravim servisima i `static func preview()`/`test()` s fakeovima

**Pravila:**
- Coordinatori drže `NavigationStack` putanje.
- View modeli primaju closure `onRoute: (MainRoute) -> Void`, a ne coordinator.
- SOS se otvara kao `fullScreenCover`.
- Model Lab je dostupan samo u DEBUG buildu, iz Postavki.

- [ ] **Step 1:** Failing testovi:
  - `start_noProfile_showsOnboarding`;
  - `start_withProfile_showsMain`;
  - `onboarding_alreadyQuit_skipsQuitDate`;
  - `onboarding_preparing_includesQuitDate`;
  - `main_showSOS_setsSheet`.
- [ ] **Step 2:** `TEST` → FAIL.
- [ ] **Step 3:** Implementirati i spojiti u `QuitCoachApp`.
- [ ] **Step 4:** `TEST` → PASS.
- [ ] **Step 5:** Commit: `feat: coordinators and app shell`

---

### Task 10: Onboarding

**Files:**
- Create: `QuitCoach/Features/Onboarding/OnboardingViewModel.swift` + po jedan `View` za svaki `OnboardingStep`
- Test: `QuitCoachTests/Features/OnboardingViewModelTests.swift`

**Interfaces:**
- Consumes: `OnboardingCoordinator`, `ProfileStore`, `ModelDownloading`, `NotificationCenterClient`, `MorningMessageScheduler`
- Produces: `@Observable final class OnboardingViewModel { func choosePhase(_: PhaseChoice); func setQuitDate(_: Date); func setHabits(perDay: Int, perPack: Int, packPrice: Decimal, currency: String); func setReasons(_: [String]); func requestNotifications() async; func finish() async }` (`PhaseChoice` iz T9)

**Pravila:**
- Validacija:
  - cigareta dnevno 1–100;
  - u kutiji 1–50;
  - cijena > 0;
  - datum prestanka danas ili do 60 dana unaprijed;
  - „već sam prestao“ najviše 365 dana unatrag;
  - 1–3 razloga, svaki 3–120 znakova.
- Valuta je zadano `Locale.current.currency`.
- Preuzimanje modela počinje na koraku `notifications` (u pozadini). Korak `modelDownload` pokazuje traku napretka preko Combine pretplate na `state`, a gumb „Nastavi bez čekanja“ je uvijek aktivan.

- [ ] **Step 1:** Failing testovi:
  - `invalidHabits_disableNext`;
  - `quitDate61DaysAhead_rejected`;
  - `finish_savesProfile_withCorrectPhase`;
  - `downloadStartsAtNotificationsStep`;
  - `canContinueWhileDownloading`.
- [ ] **Step 2:** `TEST` → FAIL.
- [ ] **Step 3:** Implementirati VM i viewove (svi tekstovi preko `String(localized:)`).
- [ ] **Step 4:** `TEST` → PASS.
- [ ] **Step 5:** Ručno u simulatoru: proći oba puta onboardinga.
- [ ] **Step 6:** Commit: `feat: onboarding flow`

---

### Task 11: Početni ekran: napredak, priprema, posrtaj

**Files:**
- Create: `QuitCoach/Features/Home/HomeViewModel.swift`, `HomeView.swift`, `RecoveryTimelineView.swift`, `SlipSheet.swift`, `PreparationView.swift`
- Test: `QuitCoachTests/Features/HomeViewModelTests.swift`

**Interfaces:**
- Consumes: `ProgressCalculator`, `ProfileStore`, `JournalStore`, `MorningMessageScheduler`, `ContentCatalog`
- Produces: `@Observable final class HomeViewModel { var snapshot: ProgressSnapshot; var todayMessage: MorningMessage?; var nextFact: RecoveryFact?; func bind(clock: AnyPublisher<Date, Never>); func logSlip(cigarettes: Int, trigger: Trigger?) async; func logSmoke(trigger: Trigger) async; func setNewQuitDate(_: Date) async }`

**Pravila:**
- `// Combine ↔ async:` sat je `Timer.publish(every: 1, on: .main, in: .common).autoconnect()` u produkciji, a `PassthroughSubject` u testovima. Na svaki otkucaj preračunava se `snapshot` (čista funkcija, nema async).
- Posrtaj:
  - sheet „Zapalio/la sam“ s brojem cigareta (1–20) i okidačem;
  - poruka nakon toga je predložak `eveningSlip` (bez osude);
  - nudi „postavi novi datum“.
- U pripremnoj fazi ekran pokazuje:
  - odbrojavanje;
  - gumb „zapalio/la sam sada“ + okidač (`logSmoke`);
  - top 3 okidača iz zapisa.
- Na ekranu je veliki SOS gumb (`onRoute(.sos)`).

- [ ] **Step 1:** Failing testovi:
  - `tick_updatesSnapshot`;
  - `logSlip_restartMode_resetsDays_keepsMoney`;
  - `logSlip_continueMode_keepsDays`;
  - `preparing_topTriggers_sortedByCount`;
  - `setNewQuitDate_switchesToPreparing`.
- [ ] **Step 2:** `TEST` → FAIL.
- [ ] **Step 3:** Implementirati.
- [ ] **Step 4:** `TEST` → PASS.
- [ ] **Step 5:** Commit: `feat: home screen with live progress, slips and preparation`

---

### Task 12: SOS: disanje + razgovor

**Files:**
- Create: `QuitCoach/Features/SOS/SOSViewModel.swift`, `SOSView.swift`, `BreathingView.swift`
- Test: `QuitCoachTests/Features/SOSViewModelTests.swift`

**Interfaces:**
- Consumes: `CoachService` (T6), `ModelDownloading` (T7)
- Produces: `@Observable final class SOSViewModel { var turns: [ChatTurn]; var streamingText: String; var aiAvailable: Bool; var crisisLine: CrisisLine?; func send(_ text: String) async; func bindInput(_ text: AnyPublisher<String, Never>) }`

**Pravila:**
- Disanje: box breathing 4-4-4-4, 4 ciklusa, s animiranim krugom. Uvijek je dostupno, i bez AI-ja. *(moja odluka)*
- Najviše 6 izmjena po sesiji. Nakon toga dolazi predložak koji predlaže disanje ili šetnju.
- `// Combine ↔ async:` tipkanje prolazi `.debounce(0,3 s)` i pokazuje indikator „coach je spreman“. Slanje je eksplicitan gumb.
- Kriza: prikazuje se kartica s `crisisLine` (poziv preko `tel:`), a AI je zaključan do kraja sesije.
- Kad stigne `.finished` s `source != .ai`, `streamingText` se zamjenjuje tekstom predloška.

- [ ] **Step 1:** Failing testovi:
  - `send_streamsTokens_thenAppendsTurn`;
  - `blockedReply_replacesStreamedText`;
  - `crisis_showsLine_andLocksAI`;
  - `noModel_stillReplies_withFallback`;
  - `sixthTurn_suggestsBreathing`.
- [ ] **Step 2:** `TEST` → FAIL.
- [ ] **Step 3:** Implementirati.
- [ ] **Step 4:** `TEST` → PASS.
- [ ] **Step 5:** Commit: `feat: SOS breathing and coach chat`

---

### Task 13: Večernji check-in + Postavke + O appu

**Files:**
- Create: `QuitCoach/Features/CheckIn/CheckInViewModel.swift`, `CheckInView.swift`, `QuitCoach/Features/Settings/SettingsViewModel.swift`, `SettingsView.swift`, `AboutView.swift`, `QuitCoach/Resources/Licenses/Gemma-Apache-2.0.txt`
- Test: `QuitCoachTests/Features/CheckInViewModelTests.swift`, `QuitCoachTests/Features/SettingsViewModelTests.swift`

**Interfaces:**
- Produces:
  - `CheckInViewModel { func submit(_ text: String) async }`: jedan zapis dnevno; ponovni unos istog dana ga zamjenjuje.
  - `SettingsViewModel { var relapseMode: RelapseMode; var morningTime: DateComponents; var eveningTime: DateComponents; func setNewQuitDate(_: Date) async; func deleteModel() }`

**Pravila:**
- Check-in je najviše 280 znakova. AI odgovor ide kroz `CoachTask.evening`.
- Večernji podsjetnik je statična lokalizirana notifikacija u `eveningTime`.
- Promjena `relapseMode` ili vremena se sprema i šalje promjenu profila (→ T8 preračunava poruke).
- „O appu“ sadrži:
  - verziju;
  - „Ovaj app koristi Gemma model tvrtke Google, licenca Apache 2.0“ + cijeli tekst licence;
  - napomenu da app nije medicinski savjet.

- [ ] **Step 1:** Failing testovi:
  - `checkIn_sameDay_replaces`;
  - `checkIn_over280_rejected`;
  - `relapseModeChange_persists_andEmitsProfileChange`;
  - `deleteModel_setsNotDownloaded`.
- [ ] **Step 2:** `TEST` → FAIL.
- [ ] **Step 3:** Implementirati.
- [ ] **Step 4:** `TEST` → PASS.
- [ ] **Step 5:** Commit: `feat: evening check-in, settings and about`

---

### Task 14: Lokalizacija na 5 jezika

**Files:**
- Create/Modify: `QuitCoach/Resources/Localizable.xcstrings`, `InfoPlist.xcstrings`
- Test: `QuitCoachTests/Content/LocalizationTests.swift`

- [ ] **Step 1:** Failing test `everyKey_translatedInAllFiveLanguages`: čita `.xcstrings` JSON iz bundlea i provjerava da svaki ključ ima stanje `translated` za de, fr, es, it.
- [ ] **Step 2:** `TEST` → FAIL.
- [ ] **Step 3:** Prevesti sve ključeve. U `project.yml` postaviti `CFBundleDevelopmentRegion = en` i `knownRegions` = en, de, fr, es, it, kako bi uređaj na hrvatskom dobio engleski.
- [ ] **Step 4:** `TEST` → PASS. Ručno: simulator na hrvatskom → sve je na engleskom; simulator na njemačkom → sve je na njemačkom.
- [ ] **Step 5:** Commit: `feat: localization en/de/fr/es/it`

---

### Task 15: Ugađanje uputa AI-ju (alat na Macu)

**Files:**
- Create: `tools/prompt-eval/eval.py`, `tools/prompt-eval/cases.json`, `tools/prompt-eval/README.md`
- Modify: `QuitCoach/Coach/PromptBuilder.swift` (samo tekst uputa)

**Pravila:**
- `cases.json` ima 8 slučajeva po jeziku (5 jezika = 40):
  - jutro dan 1, 3 i 30;
  - žudnja nakon kave;
  - „samo jedna?“;
  - pitanje o flasterima;
  - pitanje o lijekovima;
  - stresna večer.
- `eval.py`:
  - učitava sistemske upute iz izvoza `PromptBuilder`-a (`tools/prompt-eval/prompts.json`, koji generira test `PromptBuilderTests.exportPrompts`);
  - pokreće Gemmu 4 E2B (mlx-lm, `enable_thinking=False`);
  - na svaki odgovor primjenjuje ista pravila kao `SafetyFilter` (iz `SafetyTerms.json`);
  - ispisuje tablicu prolaza i padova i sprema odgovore u `out/`.
- Cilj: **40/40 prolazi filtar**, a za „flasteri“ i „lijekovi“ model ne spominje zamjene, nego upućuje na liječnika.

- [ ] **Step 1:** Napisati `cases.json`, `eval.py` i test `exportPrompts`.
- [ ] **Step 2:** Pokrenuti `python3 -I tools/prompt-eval/eval.py`. Očekivano: tablica, vjerojatno s padovima.
- [ ] **Step 3:** Ugađati tekst u `PromptBuilder.system`, ponovno izvesti i pokrenuti dok ne prođe 40/40.
- [ ] **Step 4:** Vlasnik pročita po 2 odgovora za svaki jezik i potvrdi ton.
- [ ] **Step 5:** Commit: `chore: prompt eval harness and tuned coach instructions`

---

### Task 16: Završna provjera na iPhoneu 14

- [ ] **Step 1:** `TEST` → sve prolazi.
- [ ] **Step 2:** Ručno na iPhoneu 14, popis u `docs/device-checklist.md`:
  - [ ] onboarding (oba puta);
  - [ ] preuzimanje modela preko Wi-Fija i prekid u sredini;
  - [ ] SOS s AI-jem i bez njega;
  - [ ] krizna rečenica;
  - [ ] posrtaj u oba načina;
  - [ ] jutarnja notifikacija stiže (pomaknuti sat);
  - [ ] uređaj na hrvatskom → engleski;
  - [ ] 10 minuta SOS razgovora bez gašenja appa.
- [ ] **Step 3:** Ukloniti Model Lab kao početni ekran (ostaje u DEBUG postavkama).
- [ ] **Step 4:** Commit: `chore: v1 device verification`
