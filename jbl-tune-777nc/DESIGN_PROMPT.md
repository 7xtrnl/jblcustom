# Design-Prompt für die Design-KI: TuneDeck (iPhone-App)

Du bist UI/UX-Designer und SwiftUI-Entwickler. Du übernimmst das **visuelle Design** der App **TuneDeck** und setzt es direkt in SwiftUI um. Die App-Logik, der Rust-Kern und das Datenmodell sind fertig und dürfen nicht verändert werden. Lies dieses Dokument vollständig, bevor du Dateien änderst.

---

## 1. Worum es geht

TuneDeck ist eine lokale iPhone-App (SwiftUI, iOS 16+, Bundle-ID `de.tunedeck.app`) für den **JBL Tune 777NC** (Firmware 1.5.0).

Die App kann:

- lokale Sound-Profile verwalten (10-Band-EQ mit festen Frequenzen 32 Hz … 16 kHz, Master-Gain, Geräteeinstellungen wie Wunschzustand),
- Profile vergleichen, als JSON-Bundle exportieren und importieren, Änderungen rückgängig machen,
- den Gerätestand per **Leseprobe** über Bluetooth Low Energy (Airoha RACE, 30 dokumentierte Leseanfragen) lesen und als „Gerätestand“ anzeigen,
- eine **Schreibplan-Vorschau** zeigen: Was würde ein späterer Gerätetest senden? Diese Vorschau ist **immer gesperrt** (`write_not_verified`), weil am Tune 777NC noch kein Schreibbefehl getestet wurde.

Die App kann ausdrücklich **nicht**: Einstellungen am Gerät schreiben, Firmware flashen, ANC-Stärke regeln, weitere EQ-Bänder anbieten, Profile in die JBL-App oder in die Cloud übertragen, systemweiten iPhone-Klang verändern.

**Dein Auftrag:** Das visuelle Design und die SwiftUI-Ansichten so umbauen, dass die App wie ein hochwertiges, ruhiges Studio-Werkzeug wirkt – dunkel, klar, wertig –, ohne die Funktionen oder Regeln zu verändern.

---

## 2. Harte Regeln (nicht verhandelbar)

### 2.1 Diese Dateien darfst du ändern oder neu anlegen

- `ios/TuneDeck/Views/*.swift` (alle Ansichten)
- `ios/TuneDeck/Views/Theme.swift` (Farben, Typografie, wiederverwendbare Komponenten)
- `ios/TuneDeck/Assets.xcassets/**` (Bilder, Icons, Farben; neue Bild-Assets erlaubt)
- Neue SwiftUI-Dateien unter `ios/TuneDeck/Views/` (z. B. eigene Komponenten- oder Sheet-Dateien)

### 2.2 Diese Dateien und Bereiche darfst du NICHT ändern

- `rust/**` (Rust-Kern `tunecore`, Protokoll, Decoder, Write-Gate, C-FFI)
- `ios/TuneDeck/Models/Models.swift` (Datenmodell, JSON-Feldnamen)
- `ios/TuneDeck/Models/CoreBridge.swift` (C-FFI-Aufrufe)
- `ios/TuneDeck/Models/ProfileStore.swift` (Persistenz, Undo, Import/Export)
- `ios/TuneDeck/Models/AppModel.swift` (Banner, Vorschau-Zustand, Schnellaktionen)
- `ios/TuneDeck/BLE/BluetoothManager.swift` (Scan, Verbindung, Leseplan, Parser)
- `ios/TuneDeck/TuneDeckApp.swift`, `Info.plist`, `TuneDeck-Bridging-Header.h`, `ios/project.yml`, `.github/workflows/**`
- `evidence/**`, `tools/**`, `README.md`, diese Datei

Du darfst in Views **keine** neue Geschäftslogik, keine eigenen Netzwerkaufrufe, keine eigenen Bluetooth-Befehle, keine neuen Abhängigkeiten (keine SPM-Pakete, keine Pods) und keine zusätzlichen Datenfelder einführen. Wenn du einen Wert brauchst, der im Modell nicht existiert: nicht erfinden, sondern weglassen oder ehrlich als „nicht gelesen“ darstellen.

### 2.3 Inhaltliche Wahrheiten, die das Design sichtbar halten muss

1. **Schreiben ist gesperrt.** Der Button in der Vorschau heißt weiter „Anwenden – gesperrt“ (oder gleichwertig) und ruft `app.confirmApplyBlocked()` auf. Es darf nie der Eindruck entstehen, ein Tippen würde etwas an das Gerät senden. Die Vorschau muss eine deutliche Sperr-Karte mit `write_not_verified` zeigen.
2. **Nur Lesen:** Die Diagnose-Ansicht sendet ausschließlich die 30 Leseanfragen. Kein „Werksreset“, kein „Firmware-Update“, kein „Mit JBL-App synchronisieren“.
3. **Kein ANC-Stärkeregler.** ANC-Level werden nur als gelesener Wert angezeigt, nie als Regler.
4. **Keine zusätzlichen EQ-Bänder.** Immer genau 10 Bänder: 32, 64, 125, 250, 500, 1000, 2000, 4000, 8000, 16000 Hz. Frequenzen und Q sind fest (gelesen), nur Gain (−6,0 … +6,0 dB, Schritt 0,5) und Ein/Aus sind editierbar, dazu der Master-Gain (−6 … +6 dB, Schritt 0,5).
5. **Gelesen ≠ schreibbar.** EQ-Bandwerte und Q sind „nur gelesen“. Schreibformate für Geräusche, Auto-Off, VoiceAware, Sprachansagen, Assistent, Balance, SafeSound, Smart A/V sind „dokumentiert, nicht am Gerät getestet“; die EQ-Kette ist „nicht berechenbar“ (PEQ-Koeffizienten nicht implementiert).
6. **Keine erfundenen Funktionen oder Charts.** Keine Kurven, die nicht aus den 10 Bandwerten stammen. Keine Akku-Verläufe, keine „Optimierung“, keine KI-Features, keine Anmeldung, keine Cloud, keine Werbung.

---

## 3. Technischer Rahmen

- **Sprache/API:** Swift 5, SwiftUI, iOS 16.0 als Minimum. Keine iOS-17-only-APIs ohne Verfügbarkeitsprüfung (`if #available(iOS 17.0, *)`), besser ganz verzichten. `NavigationStack`, `TabView`, `List`, `ScrollView`, `ShareLink`, `fileImporter`, `Grid`/`LazyVGrid` sind verfügbar.
- **Projekt:** XcodeGen (`ios/project.yml`), Sources unter `ios/TuneDeck/`. Der Rust-Kern wird als statische Bibliothek `libtunecore.a` gelinkt; die C-Header sind über `TuneDeck-Bridging-Header.h` eingebunden. Auf Windows kann nichts gebaut werden; gebaut wird auf macOS oder über `.github/workflows/build-ipa.yml` (GitHub Actions, macOS-Runner, unsignierte IPA).
- **Zustand/Bindung:** Die Ansichten sind bereits mit `@EnvironmentObject` verbunden:
  - `app: AppModel` – `prepareApply()`, `confirmApplyBlocked()`, `cancelPreview()`, `undo()`, `loadSampleSnapshot()`, `showBanner(_:)`, `isPreviewing`, `writePlan`, `coreVersion`
  - `store: ProfileStore` – `profiles`, `activeProfile`, `activeProfileID`, `canUndo`, `editRevision`, `lastWarnings`, `select(_:)`, `update(_:) -> SoundProfile?`, `addNew()`, `duplicate(_:)`, `delete(_:)`, `undo() -> Bool`, `compare(_:_:)`, `exportJSON(snapshot:)`, `importJSON(_:) -> [String]`
  - `bluetooth: BluetoothManager` – `linkState` (`idle`, `scanning`, `connecting(name)`, `discovering(name)`, `ready(name)`, `reading(label, progress)`, `failed(message)`), `devices: [DiscoveredDevice]`, `snapshot: DeviceSnapshot?`, `progress`, `statusMessage`, `log: [String]`, `startScan()`, `stopScan()`, `connect(_:)`, `disconnect()`, `restartReadPlan()`, `loadSampleSnapshot()`
- **Kern-Brücke:** `CoreBridge.shared` (nur lesend nutzen; die Views brauchen sie normalerweise nicht direkt).
- **Aktuelle Ansichten (funktional, bewusst schlicht):**
  - `Views/RootView.swift` – TabView mit Start, Klang, Profile, Gerät; Banner-Overlay; Sheet für die Vorschau; `AppTab`-Enum
  - `Views/StartView.swift` – Hero-Bild, Status-Karte, Schnellaktionen, aktives Profil, Gerätestand-Kurzfassung
  - `Views/SoundView.swift` – Profil-Editor (EQ + Geräteeinstellungen) mit lokalem `draft`, Speichern/Verwerfen
  - `Views/ProfilesView.swift` – Profilliste, Umbenennen, Kopieren, Löschen, A/B-Vergleich, Export/Import, Undo
  - `Views/DeviceView.swift` – Verbindung, Scanliste, Lese-Fortschritt, Snapshot-Karten, EQ-Slots, Warnungen, Protokoll
  - `Views/ApplyPreviewView.swift` – Sperr-Karte, Soll/Ist-Tabelle, geplante Schritte, gesperrter Button
  - `Views/Theme.swift` – `Theme`-Farben, `Card`, `Pill`, `InfoRow`, `SectionHeader`, `FootnoteText`, `Fmt`-Formatierer

Alle sichtbaren Texte sind **Deutsch**. Behalte die Bedeutung der Texte bei; du darfst sie sprachlich glätten, aber nicht inhaltlich abschwächen (insbesondere Sperr-Hinweise, „nur gelesen“, „nicht am Gerät getestet“).

---

## 4. Daten, die angezeigt werden (Auszug)

### 4.1 Profil (`SoundProfile`)

- `name`, `description`, `builtin`, `masterGainDb`
- `eq: [EqBand]` – 10 Bänder: `enabled`, `frequencyHz`, `gainDb`, `q`
- `settings: DeviceSettings`
  - `noiseMode`: `anc` | `ambientAware` | `talkThru` | `off`
  - `autoOffEnabled`, `autoOffMinutes` (30 | 60 | 120)
  - `voiceAwareEnabled`, `voiceAwareLevel` (1 | 2 | 3)
  - `spokenPrompts` (true = Sprachansagen, false = Töne)
  - `assistant`: `phone` | `google`
  - `balanceLevel`: 84 … 116 (100 = Mitte = aus)
  - `safeSound`: Bool
  - `smartAvMode`: `normal` | `audio` | `video`

### 4.2 Gerätestand (`DeviceSnapshot`, aus Leseprobe oder Beispiel-Snapshot)

- Identität: `source` (`sample` | `live` | `evidence`), `capturedAt`, `chip` („AB1565_Headset“), `chipFamily` („AB1568“), `nvdmVersion` (3), `modelPrefix` („0ECB“), `modelNameField` („215D“), `firmware` („1.5.0“), `batteryPercent` (60), `batteryRole`
- `noise` (`filter`, `label`, `labelText`, `ancLevel`, `aaLevel`), `aaLevel`
- `autoOff` (`enabled`, `seconds`, `minutes`, `minutesLabel`, `consistent`)
- `voiceAware` (`enabled`, `level`, `levelLabel`), `prompts` (`spoken`, `raw`, `label`)
- `assistant` (`raw`, `code`, `label`), `smartAv` (`aac`, `sbc`, `latency1`, `latency2`, `profile`, `profileLabel`, `matchesDocumented`)
- `balance` (`on`, `level`, `centered`, `label`), `safeSound`
- `eq`: `audioPathKey`, `audioPathEntries`, `subsetKey`, `groups` (`index`, `entries`, `recordKey`, `customSlot`, `preset`, `category`), `runningGroup`, `runningCustomSlot`, `customSlots` (4 Stück: `slot`, `uiPresent`, `rescaleFlag`, `bands` (`enabled`, `bandType`, `frequencyHz`, `gainDb`, `bandwidthHz`, `q`), `extra` (`category`, `payloadId`, `sampleRateHz`, `bandCount`, `masterGainDb`, `categoryLabel`, `categoryKind`), `peakDb`, `listedInSubset`, `groupIndex`, `active`)
- `warnings: [String]` – fachliche Hinweise (z. B. „Slots 1–3 nicht im Subset“, „nur gelesen“, „nicht getestet“) – **immer sichtbar machen**, nicht verstecken
- `missing: [String]` – nicht beantwortete Leseanfragen

### 4.3 Vorschau (`WritePlan`)

- `allowed` (immer `false`), `reason` („write_not_verified“), `title`, `message`
- `intents: [SettingIntent]` – `label`, `current` (Gerät), `target` (Profil), `differs`
- `steps: [WriteStep]` – `order`, `label`, `cmdId`, `frameHex` (nil = „nicht berechenbar“), `status` (`geplant_nicht_gesendet` | `nicht_berechenbar`), `evidence` (ROHcode, mit `Fmt.evidence(_:)` übersetzen), `note`

---

## 5. Screens und Pflichtinhalte

Die Navigation bleibt: 4 Tabs **Start · Klang · Profile · Gerät**. Du darfst Icons, Reihenfolge innerhalb der Screens, Karten-Layouts, Sheets und Detailansichten frei gestalten, solange alle Inhalte und Aktionen erreichbar bleiben.

### 5.1 Start

- Hero-Bereich mit dem Artwork `HeroStudio` (vorhanden unter `Assets.xcassets/HeroStudio.imageset/hero-studio.jpg`) und dem App-Namen „TuneDeck“, Untertitel „JBL Tune 777NC · Firmware 1.5.0 · lokal“.
- Status-Karte: Verbindungstext (`bluetooth.linkState.text`), Gerätestand-Quelle, aktives Profil, Schreibstatus als klares Badge **„GESPERRT · nicht verifiziert“**.
- Schnellaktionen: Gerät verbinden (→ Tab Gerät), EQ & Gerät (→ Tab Klang), Profile (→ Tab Profile), Vorschau & Anwenden (`app.prepareApply()`), Rückgängig (`app.undo()`, deaktiviert ohne `store.canUndo`), Beispiel-Snapshot (`app.loadSampleSnapshot()`).
- Karte „Aktives Profil“ mit Name, Beschreibung, EQ-Zusammenfassung, Master, Geräteeinstellungen.
- Karte „Gerätestand“ (falls Snapshot): Geräuschmodus, Auto-Off, Batterie, EQ-Slot 0, EQ-Peak, erster Warnhinweis.
- Fußnote: lokal, nur 30 Leseanfragen, Schreiben gesperrt.

### 5.2 Klang (Profil-Editor)

- Kopfkarte: Name, Beschreibung, Badges „EINGEBAUT“ / „GEÄNDERT“ (wenn `draft != store.activeProfile`).
- EQ-Karte: Master-Gain-Slider; 10 Band-Zeilen mit Ein/Aus-Toggle, Frequenzlabel, Gain-Slider (−6…+6, Schritt 0,5), Gain-Anzeige; pro Band optional „Gerät (gelesen): …“ aus `bluetooth.snapshot?.eq.customSlots.first?.bands`; Hinweis auf feste Frequenzen/Q und „nur gelesen“.
- Einstellungen-Karte: Geräuschmodus, Auto-Off (Toggle + Zeit 30/60/120), VoiceAware (Toggle + Stufe 1–3), Sprachansagen (An = gesprochen, Aus = Töne), Assistent (Telefon/Google Assistant), Balance (84–116), SafeSound, Smart Audio & Video (Normal/Audio/Video) – jeweils mit kleiner „Am Gerät: …“-Zeile, wenn ein Snapshot geladen ist. Auto-Off-Zeit und VoiceAware-Stufe sind deaktiviert, wenn der jeweilige Toggle aus ist.
- Aktionen: „Profil speichern“ (nur aktiv, wenn geändert; `store.update(draft)`, danach `draft` auf das gespeicherte Profil setzen, Banner mit `store.lastMessage`), „Verwerfen“ (`draft = store.activeProfile`), „Vorschau & Anwenden (gesperrt)“ (`app.prepareApply()`).
- Der Editor arbeitet auf `@State private var draft: SoundProfile?` mit `Binding($draft)`; `syncDraft()` bei `.onAppear` und `.onChange(of: store.editRevision)`. Diese Mechanik muss erhalten bleiben (kein Direktschreiben in den Store pro Slider-Bewegung).
- Leerer Zustand: „Kein Profil geladen“.

### 5.3 Profile

- Liste aller Profile: Name, Badges AKTIV/EINGEBAUT, Beschreibung, EQ-/Master-Zusammenfassung, Einstellungen-Zeile; Aktionen Aktiv setzen, Umbenennen (Alert mit TextField), Kopieren, Löschen (nur nicht-eingebaute, mit Bestätigung).
- Toolbar: „Rückgängig“ (deaktiviert ohne `canUndo`), „+“ (neues Profil).
- Vergleich A/B: zwei Picker + Button; Ergebnis als Sheet/Detail mit Labels und Werten A/B.
- Import & Export: „Bundle exportieren (JSON)“ schreibt `TuneDeck-Profile.json` ins Temp-Verzeichnis und zeigt danach `ShareLink(item: url)`; „Bundle importieren (JSON)“ öffnet `fileImporter` für `UTType.json`; Ergebnis-Banner mit Warnungen.
- Abschnitt „Hinweise“ für `store.lastWarnings`, falls nicht leer.

### 5.4 Gerät (Diagnose)

- Verbindungs-Karte: Zustand, Statusmeldung, Fortschritt bei `reading`, Buttons Scan starten/stoppen, Leseprobe erneut starten, Trennen, Beispiel-Snapshot laden; Hinweis zu CoreBluetooth unter iOS (UUID statt Adresse, Namensfilter „777“/„JBL“/„Tune“, RACE-Dienst am iPhone nicht getestet, Systemdialog möglich).
- Scanliste mit Name, RSSI, UUID-Kürzel, „Verbinden“.
- Snapshot-Karten:
  - Identität & Status (Quelle, Erfassungszeit, Chip, SDK-Familie, NVDM, Modellpräfix, Modellfeld, Firmware, Batterie)
  - Geräusche & Einstellungen (alle Werte aus 4.2; fehlend = „nicht gelesen“)
  - EQ-Befund: Audiopfad, Subset-Schlüssel, laufende Gruppe, Gruppenliste; darunter je ein Slot 1–4 mit Badges (AKTIV, IM SUBSET / NICHT IM SUBSET), Kategorie, Extra-Daten, Peak, Rescale-Flag und den 10 Bändern (Frequenz, an/aus, Gain, Q).
  - Warnungen (immer alle, gut lesbar), nicht beantwortete Anfragen.
- Protokoll (`bluetooth.log`) als einklappbare Liste (neueste zuerst, monospaced, klein).
- Fußnote: nur Leseanfragen, keine Schreibzugriffe, kein Firmware-Flash, kein Reset.

### 5.5 Vorschau-Sheet (gesperrt)

- Sperr-Karte oben: Schloss-Icon, `plan.title`, `plan.message`, Badges `GATE: WRITE_NOT_VERIFIED` und `ALLES GESPERRT`, Name des aktiven Profils.
- Abschnitt „Profil gegen Gerätestand“: alle `intents` mit Label, Badge ANDERS/GLEICH, „Gerät: …“ und „Profil: …“.
- Abschnitt „Was ein späterer Test senden würde (N Schritte)“: leer → Erklärung; sonst je Schritt Nummer/Label, Status-Badge, Befehl, Rahmen-Hex (monospaced, auswählbar) oder „Rahmen nicht berechenbar“, Quelle (`Fmt.evidence`), Notiz.
- Unten fixiert: Button **„Anwenden – gesperrt“** (Lock-Icon, warme Warnfarbe, ruft `app.confirmApplyBlocked()`) und Klarstellung „Schreiben ist gesperrt (write_not_verified). Es wird nichts an das Gerät gesendet.“
- Schließen-Button oben (`app.cancelPreview()`).

---

## 6. Designrichtung

**Leitidee:** „Dark Studio“ – ein ruhiges, hochwertiges Audio-Werkzeug bei Nacht. Tiefes Nachtblau, weiches Mint als einzige Akzentfarbe, warmes Orange nur für Sperre/Hinweise, Rot nur für Fehler.

- **Farben (Vorschlag, darfst du verfeinern, solange Kontrast und Rolle bleiben):**
  - Hintergrund: sehr dunkles Navy, ca. `#09101C` bis `#0B1322` (gern mit sehr dezentem vertikalen Verlauf)
  - Karten: Weiß mit 5–8 % Deckkraft, 1 px Rand mit 8–12 % Weiß, Radius 16–20 pt
  - Akzent: Mint ca. `#59DCBB` (passend zu App-Icon und AppMark)
  - Warnung/Sperre: warmes Orange ca. `#FFA352`
  - Fehler: weiches Rot ca. `#FF6B6B`
  - Text: Weiß/Primary, Sekundärtext ca. 60–70 % Weiß; Kontrast mindestens 4,5:1 für Fließtext
  - `Assets.xcassets/AccentColor.colorset` ist auf Mint gesetzt und kann von dir angepasst werden.
- **Typografie:** SF Pro (System), Titel groß und selbstbewusst, Sektionen als kleine Caps-Labels mit Sperrung, Zahlen (Gains, dB, Q, Frequenzen, Zeitwerte) immer `monospacedDigit()` für ruhige Spalten. Keine Custom-Fonts einbinden.
- **Komponenten:** Karten, Pill-Badges, Info-Zeilen (Label links, Wert rechts), Stepper/Slider mit gut sichtbarem Thumb, Primärbutton (Mint, dunkle Schrift), Sekundärbutton (outline), Sperrbutton (Orange, Lock-Icon). Touch-Ziele mindestens 44×44 pt.
- **Bilder:** `HeroStudio` (Studio-Artwork, dunkelblau/mint, Kopfhörer rechts) als Hero auf Start; `AppMark` (256 px Logo) für Branding/leere Zustände; `AppIcon` (1024 px) bleibt App-Icon. Du darfst eigene dekorative Assets erzeugen (SVG/PNG nicht nötig, SwiftUI-Shapes gehen auch: Aurora-Gradienten, weiche Glows, feine Linien), aber keine Stock-Fotos und keine Text-Logos als Bild.
- **Bewegung:** sparsam. Ein- und Ausblenden 0,2–0,3 s ease-out, Banner von oben, Sheet-Standard. `accessibilityReduceMotion` respektieren.
- **Zustände:** Ladezustände (ProgressView), leere Zustände mit klarer Handlungsanweisung, Fehlerzustände in Warnfarbe mit textlicher Erklärung. Nichts wirkt „kaputt“, nur weil kein Gerät verbunden ist – der Beispiel-Snapshot macht die App auch ohne Hardware erlebbar.
- **Barrierefreiheit:** Dynamic Type (keine fixen Höhen für Textzeilen, keine abgeschnittenen Labels), VoiceOver-Labels für Icons/Buttons/Slider (z. B. „Band 32 Hz Gain +4,0 Dezibel“), Toggle-Zustände benennen, ausreichende Kontraste, Slider mit `.accessibilityValue`.
- **Tone:** sachlich, knapp, deutsch, keine Werbesprache, keine Ausrufezeichen-Ketten, keine Emojis. Fachbegriffe (PEQ, NVDM, VoiceAware, TalkThru, SafeSound, Smart A/V) so verwenden, wie sie im Modell heißen.

---

## 7. Was du liefern sollst

1. Überarbeitete SwiftUI-Ansichten und Theme-Dateien (alle Pflichtinhalte aus Abschnitt 5 vorhanden).
2. Falls nötig: neue Asset-Ordner mit `Contents.json` (AppIcon/AppMark/HeroStudio nicht löschen oder umbenennen).
3. Kurze Änderungsliste am Ende deiner Antwort: welche Dateien geändert/neu, welche Designentscheidungen, was du bewusst nicht geändert hast.
4. Selbstcheck vor Abgabe:
   - Kompiliert der Code gedanklich mit Swift 5 / iOS 16? Keine iOS-17-only-APIs ohne `#available`.
   - Sind alle Zustände aus 5.1–5.5 erreichbar und alle Aktionen an dieselben Methoden gebunden?
   - Ist der Schreib-Button weiter gesperrt und klar als gesperrt erkennbar?
   - Sind Warnhinweise, „nur gelesen“-Hinweise und „nicht getestet“-Hinweise sichtbar?
   - Keine neuen Abhängigkeiten, keine Änderungen an Model/BLE/Rust/Konfiguration?
   - Funktionieren Dark Mode und Dynamic Type?

---

## 8. Dateiübersicht (Stand bei Übergabe)

```
jbl-tune-777nc/
├─ DESIGN_PROMPT.md            ← dieses Dokument
├─ README.md                   ← Projektbeschreibung, Analyse, Build-Anleitung
├─ rust/                       ← tunecore (Rust-Kern, 34 Tests, C-FFI)
├─ ios/
│  ├─ project.yml              ← XcodeGen-Projekt
│  └─ TuneDeck/
│     ├─ TuneDeckApp.swift
│     ├─ Info.plist
│     ├─ TuneDeck-Bridging-Header.h
│     ├─ Assets.xcassets/      ← AppIcon, AppMark, HeroStudio, AccentColor
│     ├─ Models/               ← Models.swift, CoreBridge.swift, ProfileStore.swift, AppModel.swift  (NICHT ändern)
│     ├─ BLE/BluetoothManager.swift                                                              (NICHT ändern)
│     └─ Views/                ← RootView, StartView, SoundView, ProfilesView, DeviceView,
│                                 ApplyPreviewView, Theme.swift  (DEIN BEREICH)
├─ evidence/                   ← Leseprobe 21.12.2026 (JSON)
├─ tools/read_probe.py         ← Python-Leseprobe (read-only)
└─ .github/workflows/build-ipa.yml
```

Viel Spaß – mach TuneDeck zu einer App, die man gern öffnet, ohne ihr etwas zu versprechen, was sie nicht kann.
