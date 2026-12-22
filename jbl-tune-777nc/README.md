# TuneDeck – lokale Sound-Profile & Geräte-Diagnose für den JBL Tune 777NC

TuneDeck ist eine native iPhone-App (SwiftUI + Rust-Kern) für den **JBL Tune 777NC** (Firmware 1.5.0). Sie verwaltet lokale Sound-Profile, liest den Gerätestand über eine reine **Leseprobe** (30 dokumentierte Leseanfragen) und zeigt in einer Vorschau, welche Befehle ein späterer Schreibtest senden würde – **ohne** jemals etwas an das Gerät zu schreiben.

> **Status in einem Satz:** Funktionen, Rust-Kern (34 Tests grün), App-Quellcode, Design-Prompt und diese Anleitung sind fertig; die App wurde auf Windows **nicht kompiliert** (kein Xcode) und **nicht auf einem iPhone getestet**; am Gerät wurde **nur gelesen**, nie geschrieben.

---

## Inhaltsverzeichnis

1. [Was ist TuneDeck?](#1-was-ist-tunedeck)
2. [Sicherheitsregeln](#2-sicherheitsregeln)
3. [Das Gerät und was die Leseprobe gezeigt hat](#3-das-gerät-und-was-die-leseprobe-gezeigt-hat)
4. [Was ist belegt – und was nicht?](#4-was-ist-belegt--und-was-nicht)
5. [EQ-Erkenntnisse](#5-eq-erkenntnisse)
6. [Funktionen der App](#6-funktionen-der-app)
7. [Architektur und Projektstruktur](#7-architektur-und-projektstruktur)
8. [IPA auf Windows bauen und auf das iPhone bringen](#8-ipa-auf-windows-bauen-und-auf-das-iphone-bringen)
9. [Grenzen von iOS und CoreBluetooth](#9-grenzen-von-ios-und-corebluetooth)
10. [PC-DSP: Equalizer APO / Peace](#10-pc-dsp-equalizer-apo--peace)
11. [Fahrplan für Schreibtests (noch nicht durchgeführt)](#11-fahrplan-für-schreibtests-noch-nicht-durchgeführt)
12. [Protokoll-Referenz](#12-protokoll-referenz)
13. [Quellen und rechtliche Hinweise](#13-quellen-und-rechtliche-hinweise)
14. [Offene Punkte und nächste Schritte](#14-offene-punkte-und-nächste-schritte)

---

## 1. Was ist TuneDeck?

- **Name:** TuneDeck · **Bundle-ID:** `de.tunedeck.app` · **Version:** 0.1.0
- **Zielgerät:** JBL Tune 777NC, Firmware 1.5.0 (Modellfeld `215D`, Chip `AB1565_Headset`)
- **Plattform:** iPhone, iOS 16 oder neuer, SwiftUI; Kern in Rust (`tunecore`) über eine C-Schnittstelle (JSON)
- **Daten:** alles lokal auf dem iPhone (Profile in `Application Support/TuneDeck/profiles.json`); keine Konten, keine Cloud, keine Analytics, kein Netzwerkcode
- **Bluetooth:** nur die 30 Leseanfragen der Leseprobe; Schreibbefehle sind im Kern und in der App gesperrt
- **Design:** Die funktionale SwiftUI-Oberfläche ist schlicht. Das visuelle Design übernimmt eine Design-KI mit dem fertigen Auftrag in [`DESIGN_PROMPT.md`](DESIGN_PROMPT.md).

### Was die App kann

| Bereich | Funktion |
|---|---|
| Profile | 6 eingebaute Beispielprofile (darunter der am 21.12.2026 gelesene Gerätestand), eigene Profile anlegen, umbenennen, kopieren, löschen, aktiv setzen |
| Klang | 10-Band-EQ (32 Hz … 16 kHz, Gain −6 … +6 dB in 0,5-dB-Schritten, Bänder einzeln an/aus, Master-Gain), Wunschwerte für Geräuschmodus, Auto-Off, VoiceAware, Sprachansagen, Assistent, Balance, SafeSound, Smart Audio & Video |
| Vergleich | zwei Profile A/B gegenüberstellen; Profil gegen Gerätestand in der Vorschau |
| Import/Export | alle Profile als JSON-Bundle teilen/sichern und importieren (mit Prüfung, Normalisierung und Hinweisen) |
| Rückgängig | letzte Änderung mit einem Schritt zurücknehmen (bis zu 20 Schritte) |
| Gerät | Scan, Verbindung, Leseprobe mit Fortschritt, Gerätestand mit Identität, Einstellungen, EQ-Befund, Warnhinweisen und Protokoll |
| Vorschau | Soll/Ist-Tabelle und geplante Schreibschritte; **Gate dauerhaft gesperrt** (`write_not_verified`), Button sendet nie etwas |
| Offline-Demo | Beispiel-Snapshot der Leseprobe vom 21.12.2026 ist eingebettet und funktioniert ohne Gerät |

### Was die App bewusst nicht macht

- keine Schreibzugriffe auf Geräteeinstellungen oder NV-Schlüssel
- kein Firmware-Update, kein Reset, keine Pairing-Änderungen, kein Werksreset
- kein ANC-Stärkeregler (für den 777NC nicht belegt)
- keine zusätzlichen EQ-Bänder und keine erfundenen Effekte
- kein systemweiter Klang-Eingriff auf dem iPhone (siehe Abschnitt 10)
- keine Verbindung zur JBL-App, zu JBL-Servern oder zu sozialen Netzwerken

---

## 2. Sicherheitsregeln

1. **Nur dokumentierte Befehle.** Gesendet werden ausschließlich die 30 Leseanfragen, die am 21.12.2026 vom Gerät beantwortet wurden (Allowlist in `rust/src/protocol.rs` und `tools/read_probe.py`). Alles andere wird verweigert.
2. **Kein Firmware-Flash, kein Reset, keine Umgehung von Schutzmechanismen.**
3. **Schreiben ist gesperrt.** `tunecore` kennt keinen Schalter, der Schreiben freigibt. `build_write_plan()` liefert immer `allowed: false, reason: "write_not_verified"`. Die App sendet im Vorschau-Sheet nichts.
4. **Änderungen am Gerät nur einzeln, nach ausdrücklicher Zustimmung und mit belegtem Rückweg** (Backup der gelesenen Werte, Readback, Rückrollbefehl). Bisher wurde **kein** Schreibbefehl ausgeführt – auch nicht der EQ-Test.
5. **Ehrliche Kennzeichnung.** Jede Einstellung trägt eine von vier Stufen:
   - *Protokoll anderer Modelle* – nur Wissen, nicht für den 777NC verwendet,
   - *PairFree-Doku für 777NC* – Befehlsformat dokumentiert, am 777NC nicht getestet,
   - *am Gerät gelesen* – durch die Leseprobe belegt,
   - *am Gerät geschrieben* – **nichts vorhanden**.
6. **Kein GPL-Code übernommen.** PairFree (GPL) diente nur als Faktenquelle für Protokollwissen; der Rust- und Swift-Code ist eigenständig geschrieben. Der PEQ-Koeffizienten-Algorithmus (Airoha-Bibliothek) wurde nicht portiert.

---

## 3. Das Gerät und was die Leseprobe gezeigt hat

**Leseprobe vom 21.12.2026**, ca. 1 Minute, read-only, über die gekoppelte BLE-Adresse `A8:E6:E8:48:D8:A9`:

- GATT-Dienst `5052494D-2DAB-0341-6972-6F6861424C45`
- Write-Charakteristik `43484152-2DAB-3241-6972-6F6861424C45`, Notify `43484152-2DAB-3141-6972-6F6861424C45`
- 30 Leseanfragen, 34 Notifications (inkl. Indications für Firmware und Batterie)
- Vollständiges Transkript: [`evidence/2026-12-21-readonly-ble.json`](evidence/2026-12-21-readonly-ble.json)

| Feld | Gelesener Wert |
|---|---|
| Chip | `AB1565_Headset` → SDK-Familie **AB1568** |
| NVDM-Version | `3` (nutzt die E4xx-Schlüsselbasis der PEQ) |
| Modell | Präfix `0ECB`, Modellfeld `215D` (entspricht Tune 777NC) |
| Firmware | `1.5.0` |
| Batterie | `60 %` (Rolle 0) |
| Geräuschmodus | Filter `10` = **TalkThru**; ANC-Level 0; Ambient-Aware-Level 0 (Modul 5 / Modul 7) |
| Auto-Off | **an**, 1800 s = **30 min** (zwei identische Records) |
| VoiceAware | **an**, Stufe 3 = Hoch |
| Sprachansagen | gesprochen (Index 0) |
| Assistent | `FF` = **Telefon** |
| Smart Audio & Video | `[256, 53, 150, 250]` = **Audio** |
| Balance | `on = 1`, Stufe 100 = Mitte |
| SafeSound | aus |
| EQ-Pfad | NV `E401`: `E402` (Art 0) → Subset `E402`; zweiter Eintrag `E403` (Art 1) |
| EQ-Subset | 3 Gruppen: 1) `E410`+`E42A` (Preset), 2) `E42B` (Preset), 3) `E42C` = **Custom-Slot 0** (Kategorie 101) |
| Laufende Gruppe | 3 (= Custom-Slot 0) |
| EQ-Slot 0 | 10 Bänder, alle an, Typ 2; Gains **+4,0 / +4,5 / +4,5 / +3,5 / −1,0 / 0 / 0 / +2,0 / +2,0 / 0 dB**; Q = 1,0; Bandbreite = Frequenz |
| EQ-Slot 0 Extra | Kategorie 10, Payload-ID 9, 44100 Hz, 10 Bänder, Master-Gain 0 |
| EQ-Slot 0 Peak | **+7,46 dB** (746 Hundertstel) |
| EQ-Slots 1–3 | UI-Bänder alle **aus** (Standard 200 … 16000 Hz, Q 2,0), Extra: Kategorie 101, Payload-ID 0, 44100 Hz, 0 Bänder, Master 0; Peak leer; **nicht im Subset** |

**Wichtig:** Kategorie 10 in Slot 0 ist die Airoha-Kategorie eines JBL-Presets (JBL 9 = „Off“ bzw. ein Preset). Die Bänder sind trotzdem als UI-Daten in Slot 0 gespeichert. Die drei anderen Slots liegen zwar als NV-Daten vor, sind aber nicht als Gruppen im Subset registriert – es gibt **keinen Nachweis, dass der 777NC mehrere geräteeigene Profile gleichzeitig speichern und umschalten kann**.

---

## 4. Was ist belegt – und was nicht?

| Thema | PairFree-Doku (für 777NC/Airoha) | Am Gerät gelesen | Am Gerät geschrieben |
|---|---|---|---|
| Identität, Firmware, Batterie, Gerätestand | ja | **ja** | – |
| Leseplan (30 Anfragen) | ja | **ja** | – |
| EQ-Bandwerte, Q, Peak | ja (Lesepfad) | **ja** (Slot 0) | **nein** |
| Geräuschmodus-Schreiben `0E06 00 0A <Filter> <Modus>`, Aus `0E06 00 0B` (AB1568) | ja | – | **nein** |
| ANC-/Ambient-Level `0E06 00 1E <u16>` | nur andere Modelle (z. B. Club Pro+) | Level nur gelesen | **nein**, nicht in der App |
| Auto-Off `2C82 01 00 <on u16> <s u16>` | ja | Wert gelesen | **nein** |
| VoiceAware `2C82 07 00 <on>` / `2C82 06 00 <Stufe u16>` | ja | Wert gelesen | **nein** |
| Sprachansagen `2C82 09 00 <00|FF>` | ja (kein „Aus“ für Ansagen) | Wert gelesen | **nein** |
| Assistent `0A01 EA F2 <byte>` + `0A09 EA F2` | ja | Wert gelesen | **nein** |
| Balance `0036 <on> <84..116>` | ja | Wert gelesen | **nein** |
| SafeSound `0015 <0|1>` | ja | Wert gelesen | **nein** |
| Smart A/V `1101 A8 00` + 2×u16 + 2×u32 | ja (Werte Normal/Audio/Video) | Wert gelesen | **nein** |
| EQ-Schreibkette (`0E2B`, `0E03`, `0A01 EF00/EF10/EF20/E42C`, `09FD`, `0900`) | ja (Kette beschrieben) | Struktur gelesen | **nein**; Koeffizienten nicht implementiert |
| Mehrere geräteeigene Profile | nicht belegt | **nicht belegt** (Slots 1–3 nicht im Subset) | **nein** |
| Firmware-Update, Reset, Pairing | bewusst ausgeschlossen | – | **nein** |

**Was die App daraus macht:** Sie zeigt alle gelesenen Werte, plant Schreibbefehle nur als Vorschau mit Quellenangabe und lässt das Gate zu. Die EQ-Schritte sind als „nicht berechenbar“ markiert, weil die Koeffizientenberechnung (Airoha-PEQ) nicht Teil von `tunecore` v0.1 ist.

---

## 5. EQ-Erkenntnisse

### Aufbau am Gerät (gelesen)

- Der Audio-Pfad (`E401`, NV-Lesen 1000 Bytes) nennt den PEQ-Subset-Schlüssel: erster Eintrag mit Art 0 → `E402`.
- Das Subset (`E402`) enthält drei Gruppen:
  1. zwei Einträge (`E410`, `E42A`) – Preset-Gruppe (Kategorie 1),
  2. ein Eintrag (`E42B`) – Preset-Gruppe (Kategorie 2),
  3. ein Eintrag (`E42C`) – Custom-Gruppe; `E42C − (E410 + 28) = 0` → **Custom-Slot 0** (Kategorie 101).
- Die laufende Gruppe (Modul 0, `0901`) ist **3**, also Custom-Slot 0.
- UI-Daten (`EF00 + Slot`): 5 Kopfbytes (Rescale-Flag, 4 Nullen), danach 10 Bänder × 18 Bytes: aktiv (u8), Typ (u8, hier 2 = Peak), Frequenz, Gain, Bandbreite und Q als i32 in Hundertsteln (Little Endian).
- Extra-Daten (`EF10 + Slot`): Kategorie, Payload-ID, Samplerate (i32), Bandanzahl (u16), Master-Gain (i32, Hundertstel dB).
- Peak (`EF20 + Slot`): i32 in Hundertsteln dB.

### Slot 0 im Detail

| Band | Hz | Gain | Q | Bandbreite |
|---|---|---|---|---|
| 1 | 32 | +4,0 dB | 1,0 | 32 Hz |
| 2 | 64 | +4,5 dB | 1,0 | 64 Hz |
| 3 | 125 | +4,5 dB | 1,0 | 125 Hz |
| 4 | 250 | +3,5 dB | 1,0 | 250 Hz |
| 5 | 500 | −1,0 dB | 1,0 | 500 Hz |
| 6 | 1000 | 0,0 dB | 1,0 | 1 kHz |
| 7 | 2000 | 0,0 dB | 1,0 | 2 kHz |
| 8 | 4000 | +2,0 dB | 1,0 | 4 kHz |
| 9 | 8000 | +2,0 dB | 1,0 | 8 kHz |
| 10 | 16000 | 0,0 dB | 1,0 | 16 kHz |

Alle Bänder aktiv, Typ 2, Peak +7,46 dB, Master-Gain 0. Die Kurve ist ein kräftiger Bass-/V-Präsence-ähnlicher Preset („Bass/Power“-Charakter), aber die genaue JBL-Bezeichnung ist nicht belegt – deshalb heißt das eingebaute Profil neutral **„Gerätestand 21.12.2026 (gelesen)“**.

### Was das für die App bedeutet

- Die App bildet EQ-Profile mit genau diesen 10 festen Frequenzen ab; Frequenz und Bandbreite/Q-Werte des Geräts werden nur gelesen und angezeigt, nicht als editierbar vorgetäuscht.
- Der Peak wird pro Slot angezeigt (Slot 0: 7,46 dB; Slots 1–3 leer).
- Eine EQ-Änderung erzeugt in der Vorschau genau einen Schritt „EQ-Kette (PEQ) … nicht berechenbar“ – ohne Koeffizienten gäbe es keine gültige Schreibkette, und ohnehin ist Schreiben gesperrt.

---

## 6. Funktionen der App

Die App hat vier Tabs und ein Vorschau-Sheet:

### Start
Hero-Artwork, Status-Karte (Verbindung, Gerätestand, aktives Profil, Schreibstatus **GESPERRT**), Schnellaktionen (Gerät verbinden, EQ & Gerät, Profile, Vorschau & Anwenden, Rückgängig, Beispiel-Snapshot), Karten für das aktive Profil und den Gerätestand.

### Klang
Profil-Editor mit lokalem Entwurf (`draft`): Speichern normalisiert über den Rust-Kern und legt einen Undo-Punkt an; Verwerfen stellt den Stand des aktiven Profils wieder her. Zeigt pro Band optional den gelesenen Gerätewert und pro Einstellung die „Am Gerät“-Zeile aus dem Snapshot.

### Profile
Liste mit Badges (AKTIV, EINGEBAUT), Aktionen (Aktiv setzen, Umbenennen, Kopieren, Löschen nur für eigene Profile), A/B-Vergleich, JSON-Bundle-Export über das iOS-Teilen-Blatt, JSON-Import über den Dateiauswähler, Hinweisliste und Rückgängig in der Toolbar. Eingebaute Profile sind geschützt; Importe erhalten bei ID-Kollision eine neue ID.

### Gerät (Diagnose)
Scan (Namensfilter „777“, „JBL“, „Tune“), Verbindung zum RACE-Dienst, Abonnieren der Notifications, automatischer Leseplan (30 Anfragen, je ca. 1,4 s Sammelfenster), Decoder-Auswertung, Fortschritt, Protokoll (maximal 250 Zeilen), Snapshot-Karten inkl. EQ-Gruppen und Slot-Karten mit allen 10 Bändern, Warnhinweise und nicht beantwortete Anfragen. Ohne Gerät lässt sich der eingebettete Beispiel-Snapshot laden.

### Vorschau-Sheet
Sperr-Karte mit `write_not_verified`, Soll/Ist-Tabelle aller Einstellungen, geplante Schritte mit Befehl, Rahmen-Hex (oder „nicht berechenbar“), Quelle und Notiz. Der Button **„Anwenden – gesperrt“** ruft `confirmApplyBlocked()` auf und zeigt nur ein Banner, dass nichts gesendet wurde.

### Normalisierung und Grenzen der Profile

| Feld | Regel |
|---|---|
| EQ | genau 10 Bänder, Frequenzen 32 … 16000 Hz fest |
| Gain / Master | −6,0 … +6,0 dB, auf 0,01 dB gerundet (UI: 0,5-dB-Schritte) |
| Q | 0,3 … 10,0 (am Gerät gelesen: 1,0 in Slot 0) |
| Geräuschmodus | `anc`, `ambientAware`, `talkThru`, `off` |
| Auto-Off | an/aus; 30, 60 oder 120 Minuten (dokumentierte Optionen) |
| VoiceAware | an/aus; Stufe 1–3 |
| Assistent | `phone` oder `google` |
| Balance | 84 … 116; 100 = Mitte = aus |
| Smart A/V | `normal`, `audio`, `video` |

---

## 7. Architektur und Projektstruktur

```
jbl-tune-777nc/
├─ README.md                     ← diese Datei
├─ DESIGN_PROMPT.md              ← Auftrag für die Design-KI
├─ evidence/
│  └─ 2026-12-21-readonly-ble.json     ← echte Leseantworten (30 Anfragen, 34 Notifications)
├─ tools/
│  └─ read_probe.py              ← Python-Leseprobe (read-only, bleak)
├─ rust/                         ← Crate `tunecore` (statische Bibliothek + rlib)
│  ├─ Cargo.toml
│  ├─ src/lib.rs
│  ├─ src/profile.rs             ← Profilmodell, Normalisierung, 6 Beispielprofile, Vergleich, Bundle
│  ├─ src/protocol.rs            ← RACE-Framing/Parser, Leseplan (30 Anfragen)
│  ├─ src/decode.rs              ← Decoder Evidenz/Live → DeviceSnapshot
│  ├─ src/write_plan.rs          ← Schreibplan-Vorschau, Gate immer gesperrt
│  └─ src/ffi.rs                 ← C-Schnittstelle (JSON) für Swift
├─ ios/
│  ├─ project.yml                ← XcodeGen-Projekt (iOS 16, Bundle-ID de.tunedeck.app)
│  └─ TuneDeck/
│     ├─ TuneDeckApp.swift
│     ├─ Info.plist · TuneDeck-Bridging-Header.h
│     ├─ Assets.xcassets/        ← AppIcon (1024), AppMark, HeroStudio, AccentColor
│     ├─ Models/Models.swift     ← Codable-Modelle (JSON namensgleich zu Rust)
│     ├─ Models/CoreBridge.swift ← ruft die C-Funktionen, prüft {ok,error}
│     ├─ Models/ProfileStore.swift ← Persistenz, Undo, Import/Export
│     ├─ Models/AppModel.swift   ← Banner, Vorschau, Schnellaktionen
│     ├─ BLE/BluetoothManager.swift ← CoreBluetooth, Leseplan, RACE-Parser
│     └─ Views/                  ← Root, Start, Sound, Profiles, Device, ApplyPreview, Theme
└─ .github/workflows/build-ipa.yml ← baut unsignierte IPA auf macOS-Runner
```

### Rust-Kern `tunecore` (v0.1.0, 34 Tests)

- **profile**: `SoundProfile`, `normalize_profile()`, `sample_profiles()`, `compare_profiles()`, `export_bundle()`, `import_bundle()`; 6 Beispielprofile, darunter `builtin-device-read` mit den gelesenen Werten.
- **protocol**: RACE-Rahmen `05 | Typ | Länge u16 LE | ID u16 LE | Payload`; Parser für geteilte BLE-Notifications; Leseplan mit 30 Einträgen (Schlüssel, Label, Gruppe, Befehl, Payload, Rahmen-Hex, Notiz). Ein Test vergleicht alle 30 Rahmen mit dem `tx` der Evidenzdatei.
- **decode**: `decode_evidence()`, `decode_payloads_json()`, `sample_snapshot()`; Antwortlayouts je Befehl (NV `[Länge u16][Daten]`, MMI `[Modul u16][Status][Daten]`, Config `[Status][Modul u16][Daten]`, einfache `[Status][Daten]`, Firmware/Batterie-Indications). Tests prüfen jeden gelesenen Wert, die Warnungen, fehlende Antworten und unbekannte Werte.
- **write_plan**: vergleicht Profil mit Snapshot, baut Rahmen-Hex für dokumentierte Befehle und markiert EQ als nicht berechenbar; `allowed` ist immer `false`.
- **ffi**: `tunecore_*`-Funktionen, JSON-Hüllen `{ok:true,…}` / `{ok:false,error:"…"}`, `tunecore_free_string()`.
- Tests laufen lassen: `cd rust && cargo test` (auf Windows mit Rust stabil geprüft: **34 bestanden**).

### Swift-Schicht

- `CoreBridge` ruft die C-Funktionen über den Bridging-Header auf und dekodiert die JSON-Hüllen in die `Codable`-Modelle.
- `ProfileStore` speichert `profiles.json` atomar, normalisiert über den Kern, verwaltet Undo (20 Schritte), Import/Export und `editRevision` für den Editor.
- `BluetoothManager` scannt, verbindet, abonniert Notifications, parst RACE-Rahmen und führt den Leseplan sequenziell aus (1,4 s Fenster je Anfrage). Schreibbefehle gibt es in der Klasse nicht.
- `AppModel` hält Vorschau-Zustand und Banner; der „Anwenden“-Weg endet immer in `confirmApplyBlocked()`.

### CI-Workflow

`.github/workflows/build-ipa.yml` (manuell startbar, `workflow_dispatch`) testet den Rust-Kern, baut `libtunecore.a` für `aarch64-apple-ios`, erzeugt mit XcodeGen das Xcode-Projekt, archiviert unsigniert (`CODE_SIGNING_ALLOWED=NO`), packt `Payload/TuneDeck.app` zu `TuneDeck-unsigned.ipa` und lädt sie als Artefakt hoch.

---

## 8. IPA auf Windows bauen und auf das iPhone bringen

Auf Windows gibt es kein Xcode. Der übliche Weg ist deshalb: **Bauen in der Cloud (GitHub Actions, macOS) → unsignierte IPA herunterladen → auf Windows mit einem Sideload-Tool signieren und installieren.**

### Variante A: GitHub Actions (empfohlen, kostenlos)

1. Den Ordner `jbl-tune-777nc/` als Repository zu GitHub hochladen (privates Repository genügt). Der Ordnerinhalt muss die Wurzel des Repos sein (`.github/workflows/build-ipa.yml`, `rust/`, `ios/`).
2. Auf GitHub: **Actions → „Build unsigned IPA“ → Run workflow**.
3. Nach ca. 5–10 Minuten das Artefakt **`TuneDeck-unsigned-ipa`** herunterladen und entpacken → `TuneDeck-unsigned.ipa`.
4. Signieren und installieren mit einem Sideload-Tool auf Windows:
   - **Sideloadly** (kostenlos): IPA hineinziehen, iPhone per Kabel verbinden, Apple-ID eintragen, starten.
   - **AltStore / SideStore** (Alternative, Einrichtung auf Windows bzw. mit Anisette-Server): IPA in AltStore öffnen.
5. Auf dem iPhone: **Einstellungen → Allgemein → VPN & Geräteverwaltung** → Entwicklerprofil der Apple-ID bestätigen; App starten; Bluetooth erlauben.

**Grenzen der kostenlosen Apple-ID (Personal Team):**

- Signatur gilt **7 Tage**, danach muss neu signiert werden (Sideloadly/AltStore können das mit einem angeschlossenen Gerät bzw. im Hintergrund verlängern).
- Maximal **3 Apps** gleichzeitig auf dem Gerät, **10 App-IDs pro 7 Tage**.
- Nur eigene Geräte (die UDID des iPhones wird ins Profil aufgenommen).
- App bleibt eine Entwickler-/Sideload-App, kein App-Store-Release.

**Apple Developer Program (99 USD/Jahr):** Ad-hoc-Profile für bis zu 100 registrierte Geräte, Signatur bis 1 Jahr, mehr Kontrolle; weiterhin Installation außerhalb des App Store nötig (Ad-hoc-IPA, TestFlight oder App Store).

### Variante B: Mac mit Xcode (falls vorhanden)

```bash
# 1) Rust-Ziel und Kern bauen
rustup target add aarch64-apple-ios
cargo build --release --target aarch64-apple-ios --manifest-path rust/Cargo.toml
# 2) Xcode-Projekt erzeugen
brew install xcodegen
cd ios && xcodegen generate
# 3) Öffnen, Team wählen, auf eigenem iPhone ausführen – oder unsigniert archivieren:
xcodebuild -project TuneDeck.xcodeproj -scheme TuneDeck -configuration Release \
  -sdk iphoneos -destination 'generic/platform=iOS' \
  -archivePath /tmp/TuneDeck.xcarchive CODE_SIGNING_ALLOWED=NO archive
```

### Was auf Windows selbst nicht geht

- Swift-Code kompilieren oder die App bauen (kein Xcode/Swift-Toolchain für iOS unter Windows).
- Eine IPA direkt aufs iPhone installieren (dafür dienen Sideloadly/AltStore/iTunes-Treiber).
- Der Rust-Kern lässt sich auf Windows testen (`cargo test`), aber nicht für iOS linken (dafür fehlt der Apple-SDK).

### Ehrliche Erwartung

Der Swift-Code wurde sorgfältig geschrieben, aber **nicht auf einem Mac kompiliert**. Rechne beim ersten CI-Lauf mit kleineren Compilerfehlern (häufigste Kandidaten: SwiftUI-Modifier-Details oder CoreBluetooth-Delegate-Isolation). Die Rust-Seite ist dagegen mit 34 Tests geprüft. Nach dem ersten erfolgreichen Build ist die App auf dem iPhone noch nicht getestet – insbesondere nicht die BLE-Verbindung (siehe nächster Abschnitt).

---

## 9. Grenzen von iOS und CoreBluetooth

- **Kein systemweiter EQ/DSP:** iOS erlaubt Apps nicht, den Ton anderer Apps (Spotify, YouTube …) zu verändern. TuneDeck klanglich wirksam wird nur über die EQ-Speicherung **auf dem Gerät** – und die ist gesperrt, bis Schreibzugriffe getestet sind.
- **CoreBluetooth statt klassischem SPP:** Der 777NC spricht Airoha RACE. Am Windows-PC funktionierte die BLE-GATT-Variante über die gekoppelte Adresse. Ob das iPhone den Dienst `5052494D-…` im angebotenen GATT-Profil sieht, ist **nicht getestet**; unter iOS gibt es keinen Zugriff auf klassische SPP-Kanäle.
- **Keine BLE-Adresse unter iOS:** CoreBluetooth identifiziert Geräte per UUID (`identifier`), nicht per MAC-Adresse. Der Scan filtert deshalb auf Namen mit „777“, „JBL“ oder „Tune“.
- **Vordergrund:** Der Leseplan läuft nur, solange die App aktiv ist. Der Hintergrundmodus `bluetooth-central` ist nicht aktiviert; er würde Scans mit Service-UUIDs erlauben, der RACE-Dienst ist aber möglicherweise nicht im Advertisement enthalten.
- **Systemdialoge:** Manche Geräte verlangen Pairing oder eine Bestätigung beim Abonnieren von Notifications.
- **Kein Shortcuts-/Siri-Zugriff auf BLE:** iOS bietet keine Shortcuts-Aktion „Bluetooth-GATT schreiben“. Schnellaktionen sind deshalb nur App-interne Abläufe (Tab-Wechsel, Vorschau, Undo, Beispiel-Snapshot).
- **Sideloading umgeht diese Grenzen nicht.** Es ändert nur, wie die App aufs Gerät kommt.

---

## 10. PC-DSP: Equalizer APO / Peace

Equalizer APO mit Peace ist eine **Klangverarbeitung am Windows-PC** (System-EQ für die Audioausgabe des Rechners). Das ist **kein** Hardware-Tuning des Tune 777NC und **kein** systemweiter iPhone-DSP. Wer am PC Musik hört und den Klang dort anpassen will, kann Equalizer APO/Peace separat nutzen; TuneDeck überträgt keine PC-Einstellungen auf das Gerät. Die App-Presets sind reine Soll-Profile für den 777NC und werden erst nach bestandenen Schreibtests relevant.

---

## 11. Fahrplan für Schreibtests (noch nicht durchgeführt)

Die Zustimmung zu einem Schreibtest („Alles inklusive EQ-Test“) liegt vor, **ausgeführt wurde nichts**. Bevor das Gate geöffnet werden kann, gilt für jeden Test:

1. **Ein** Schreibbefehl, **ein** Wert, **eine** Sitzung.
2. Vorher: Leseprobe als Backup (`evidence/`-JSON mit Zeitstempel), Zielwert und erwarteter Rahmen notieren.
3. Schreiben, Antwort prüfen (Status 0), **Readback** mit dem passenden Lesebefehl, mit dem Backup vergleichen.
4. **Rückweg:** Befehl mit dem Backup-Wert vorbereiten und bei Abweichung sofort zurückschreiben; erneut lesen.
5. Bei Fehler, Verbindungsabbruch oder unklarer Antwort: stoppen, nicht wiederholen, Backup einspielen, Ergebnis dokumentieren.
6. Erst wenn ein Test belegt ist (Schreiben + Readback + Rückweg), darf genau dieser Befehl im Kern freigegeben werden (`write_not_verified` bleibt sonst).

Vorgeschlagene Reihenfolge (jeweils kleinster Risikopunkt zuerst):

| Nr. | Test | Befehl | Backup/Rückweg |
|---|---|---|---|
| 1 | SafeSound an/aus | `0015 01` / `0015 00` | lesen `0014`, zurückschreiben `0015 00` |
| 2 | Balance-Stufe (+1, zurück) | `0036 01 <Stufe>` / `0036 00 64` | lesen `0037` |
| 3 | Sprachansagen Töne/Sprachansagen | `2C82 09 00 FF` / `2C82 09 00 00` | lesen `2C83 09 00` |
| 4 | Auto-Off 60 → 30 min | `2C82 01 00 01 00 2C 01` | lesen `2C83 01 00` |
| 5 | VoiceAware-Schalter/Stufe | `2C82 07 00 …`, `2C82 06 00 …` | lesen `2C83 07/06 00` |
| 6 | Smart A/V Normal/Audio/Video | `1101 A8 00 …` | lesen `1101 A9 00` |
| 7 | Geräuschmodus (TalkThru → ANC → TalkThru) | `0E06 00 0A 01 00` / `0E06 00 0A 0A 04` | lesen `0901 05 00` |
| 8 | Assistent Telefon ↔ Google | `0A01 EA F2 FF/01` + `0A09 EA F2` | lesen `0A00 EA F2 02 00` |
| 9 | EQ (zuletzt) | Koeffizienten-Engine nötig, noch nicht implementiert | UI/Extra/Peak lesen, Backup vorhalten |

Der EQ-Test ist zusätzlich blockiert, weil `tunecore` die Airoha-PEQ-Koeffizienten nicht berechnet und kein GPL-Code übernommen wurde.

---

## 12. Protokoll-Referenz

### RACE-Rahmen (Airoha)

```
05 | Typ | Länge u16 LE (= ID + Payload) | ID u16 LE | Payload
```

- Typen: `5A` Befehl, `5B` Antwort, `5C` Befehl ohne Antwort, `5D` Indication
- keine Checksumme, Mehrbyte-Felder Little Endian
- Antworten: `5B`/`5D` beginnen mit Status (0 = ok); NV-Lesen (`0A00`) antwortet `[Länge u16][Daten]` ohne Status; Modul-Lesen (`0901`) `[Modul u16][Status][Daten]`; Config-Lesen (`2C83`) `[Status][Modul u16][Daten]`
- Firmware (`1C07`) und Batterie (`0CD6`) liefern zuerst `5B` mit Status und kurz darauf `5D` mit Rolle, Länge und Text bzw. Prozent – deshalb sammelt der Leseplan ca. 1,4 s pro Anfrage.

### Leseplan (30 Anfragen, Reihenfolge der Leseprobe)

| # | Schlüssel | Befehl | Payload | Antwort |
|---|---|---|---|---|
| 1 | `chip` | `0A00` | `02 10 E8 03` | NV 1002, 1000 B |
| 2 | `nvdmVersion` | `0A00` | `01 10 01 00` | NV 1001, 1 B |
| 3 | `model` | `0A00` | `03 10 64 00` | NV 1003, 100 B |
| 4 | `firmware` | `1C07` | `00` | Text |
| 5 | `battery` | `0CD6` | `00` | Prozent |
| 6 | `noise` | `0901` | `05 00` | Filter, ANC-Level |
| 7 | `aaLevel` | `0901` | `07 00` | AA-Level |
| 8 | `autoOff` | `2C83` | `01 00` | an, Sekunden |
| 9 | `voiceAwareSwitch` | `2C83` | `07 00` | 0/1 |
| 10 | `voiceAwareLevel` | `2C83` | `06 00` | Stufe |
| 11 | `prompts` | `2C83` | `09 00` | 0 = gesprochen, 255 = Töne |
| 12 | `assistant` | `0A00` | `EA F2 02 00` | FF Telefon, 01 Google |
| 13 | `smartAv` | `1101` | `A9 00` | 2×u16, 2×u32 |
| 14 | `balance` | `0037` | – | on, Stufe |
| 15 | `safeSound` | `0014` | – | 0/1 |
| 16 | `eqPath` | `0A00` | `01 E4 E8 03` | NV E401 |
| 17 | `eqSubset` | `0A00` | `02 E4 E8 03` | NV E402 |
| 18 | `eqRunning` | `0901` | `00 00` | laufende Gruppe |
| 19–22 | `eqUi0` … `eqUi3` | `0A00` | `0N EF E8 03` | NV EF00+N |
| 23–26 | `eqExtra0` … `eqExtra3` | `0A00` | `1N EF E8 03` | NV EF10+N |
| 27–30 | `eqPeak0` … `eqPeak3` | `0A00` | `2N EF E8 03` | NV EF20+N |

Die exakten Rahmen-Hex-Werte stehen in `rust/src/protocol.rs` (`read_plan()`) und werden im Test gegen `evidence/2026-12-21-readonly-ble.json` geprüft.

### Schreibformate (dokumentiert, nicht am 777NC getestet; nur Vorschau)

| Einstellung | Befehl | Payload |
|---|---|---|
| Geräuschmodus (AB1568) | `0E06` | `00 0A <Filter> <Modus>` (ANC `01 00`, Ambient Aware `09 04`, TalkThru `0A 04`); Aus `00 0B` |
| Auto-Off | `2C82` | `01 00 <on u16> <Sekunden u16>` |
| VoiceAware | `2C82` | Schalter `07 00 <on>`; Stufe `06 00 <Stufe u16>` |
| Sprachansagen | `2C82` | `09 00 <00 = gesprochen | FF = Töne>` |
| Assistent | `0A01` + `0A09` | `EA F2 <FF Telefon | 01 Google>`; Reload `EA F2` |
| Balance | `0036` | `<on> <84…116>` (100 = Mitte = aus) |
| SafeSound | `0015` | `<00 | 01>` |
| Smart Audio & Video | `1101` | `A8 00` + `u16 u16 u32 u32`: Normal `[256, 46, 150, 250]`, Audio `[256, 53, 150, 250]`, Video `[197, 46, 100, 250]` |
| EQ-Kette (nicht implementiert) | `0E2B`, `0E03`, `0A01`, `09FD`, `0900` | UI-Daten (5 + 10×18 B) + Peak; Echtzeit-Koeffizienten; NV EF00/EF10/EF20/E42C; Save; Gruppe wählen; Readback |

---

## 13. Quellen und rechtliche Hinweise

- **PairFree-Projekt** (Dokumentation `docs/jbl/PROTOCOL.md`, `data/jbl/devices.json`, `commands.json` sowie Android-Quellcode `JblSession.kt`, `JblExtras.kt`, `JblAirohaEq.kt`, `JblAirohaAssistant.kt`, `RacePacket.kt` u. a.): diente ausschließlich als **Faktenquelle** für Befehls-IDs, Payload-Layouts und dokumentierte Gerätewerte des 777NC. PairFree steht unter GPL; es wurde **kein Code** kopiert oder übersetzt. Die Nennung erfolgt als Quellenangabe.
- **Eigene Leseprobe** vom 21.12.2026 (`tools/read_probe.py`, Evidenz-JSON) mit bleak 3.1.0 auf Windows.
- **Airoha PEQ:** Der Koeffizienten-Algorithmus aus Airohas nativer Bibliothek (`libnative-peq.so`, in PairFree als `AirohaPeq.kt` portiert) wurde bewusst **nicht** übernommen (GPL-Nähe und fehlende Schreibverifikation).
- **Marken:** JBL und Tune sind Marken ihrer jeweiligen Inhaber (Harman/Samsung). Dieses Projekt steht in keiner Verbindung zu JBL, Harman oder Airoha und ist kein offizielles Produkt.
- **Haftung:** Nutzung auf eigenes Risiko. Die App sendet nur dokumentierte Leseanfragen; Schreibzugriffe sind gesperrt. Änderungen an der Firmware oder an Schutzmechanismen sind nicht Teil dieses Projekts.

---

## 14. Offene Punkte und nächste Schritte

1. **Erster Build:** Repository zu GitHub hochladen, Workflow starten, Compilerfehler (falls vorhanden) beheben, IPA mit Sideloadly auf das iPhone bringen.
2. **iPhone-BLE-Test:** Scan, Verbindung, RACE-Dienst, Notifications, Leseprobe mit den 30 Anfragen; Abweichungen (z. B. Dienst nicht sichtbar, Pairing-Dialog) dokumentieren.
3. **Design-Übergabe:** `DESIGN_PROMPT.md` an die Design-KI geben; Ergebnis gegen die Checkliste in Abschnitt 7 des Prompts prüfen.
4. **Optional:** Schreibtests nach dem Fahrplan in Abschnitt 11 – einzeln, mit Zustimmung, Backup und Rückweg. Erst danach kann das Gate schrittweise geöffnet werden.
5. **Optional:** PEQ-Koeffizienten-Engine (eigene Implementierung, mit Testvektoren belegt) – Voraussetzung für einen EQ-Schreibtest.
6. **Nicht geplant:** Firmware-Flash, Reset, Pairing-Änderungen, Cloud-Synchronisation, systemweiter iPhone-DSP.
