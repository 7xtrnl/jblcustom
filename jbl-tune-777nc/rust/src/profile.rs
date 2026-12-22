//! Profilmodell für TuneDeck.
//!
//! Ein Profil ist ein lokaler Soll-Zustand: EQ (10 feste Bänder), Master-Gain und
//! gewünschte Geräteeinstellungen. Nichts davon wird automatisch an ein Gerät gesendet.

use crate::decode::DeviceSnapshot;
use serde::{Deserialize, Serialize};
use std::collections::HashSet;

pub const SCHEMA_VERSION: u32 = 1;
pub const BUNDLE_APP: &str = "TuneDeck";

/// Frequenzen der zehn EQ-Bänder, wie sie am Tune 777NC gelesen wurden (Slot 0, NV EF00).
pub const BAND_FREQUENCIES_HZ: [u32; BAND_COUNT] = [32, 64, 125, 250, 500, 1000, 2000, 4000, 8000, 16000];
pub const BAND_COUNT: usize = 10;

/// Laut PairFree-Gerätedatei (777NC: `eq.range`): −6 … +6 dB pro Band.
pub const GAIN_MIN_DB: f64 = -6.0;
pub const GAIN_MAX_DB: f64 = 6.0;
/// Bandbreite Q: am Gerät gelesen Q = 1,0 (Slot 0) bzw. Q = 2,0 (leere Slots 1–3).
pub const Q_MIN: f64 = 0.3;
pub const Q_MAX: f64 = 10.0;

/// Auto-Off-Optionen laut PairFree-Gerätedatei für den 777NC.
pub const AUTO_OFF_OPTIONS_MINUTES: [u32; 3] = [30, 60, 120];

/// Balance-Stufe: 84 … 116, 100 ist die Mitte (dann ist Balance aus).
pub const BALANCE_MIN: u8 = 84;
pub const BALANCE_MAX: u8 = 116;
pub const BALANCE_CENTER: u8 = 100;

pub const VOICE_AWARE_LEVEL_MIN: u8 = 1;
pub const VOICE_AWARE_LEVEL_MAX: u8 = 3;

pub const NOISE_MODES: [&str; 4] = ["off", "anc", "ambientAware", "talkThru"];
pub const SMART_AV_MODES: [&str; 3] = ["normal", "audio", "video"];
pub const ASSISTANTS: [&str; 2] = ["phone", "google"];

#[derive(Serialize, Deserialize, Clone, Debug, PartialEq)]
#[serde(rename_all = "camelCase")]
pub struct EqBand {
    pub enabled: bool,
    pub frequency_hz: f64,
    pub gain_db: f64,
    pub q: f64,
}

/// Gewünschte Geräteeinstellungen. Alle Werte sind Soll-Werte des Profils,
/// kein Nachweis, dass das Gerät sie annimmt (Schreibzugriffe sind ungetestet).
#[derive(Serialize, Deserialize, Clone, Debug, PartialEq)]
#[serde(rename_all = "camelCase")]
pub struct DeviceSettings {
    /// "off" | "anc" | "ambientAware" | "talkThru"
    pub noise_mode: String,
    pub auto_off_enabled: bool,
    pub auto_off_minutes: u32,
    pub voice_aware_enabled: bool,
    pub voice_aware_level: u8,
    pub spoken_prompts: bool,
    /// "phone" | "google"
    pub assistant: String,
    pub balance_level: u8,
    pub safe_sound: bool,
    /// "normal" | "audio" | "video"
    pub smart_av_mode: String,
}

impl Default for DeviceSettings {
    fn default() -> Self {
        DeviceSettings {
            noise_mode: "anc".to_string(),
            auto_off_enabled: true,
            auto_off_minutes: 60,
            voice_aware_enabled: false,
            voice_aware_level: 2,
            spoken_prompts: true,
            assistant: "phone".to_string(),
            balance_level: BALANCE_CENTER,
            safe_sound: false,
            smart_av_mode: "normal".to_string(),
        }
    }
}

#[derive(Serialize, Deserialize, Clone, Debug, PartialEq)]
#[serde(rename_all = "camelCase")]
pub struct SoundProfile {
    pub schema_version: u32,
    pub id: String,
    pub name: String,
    pub description: String,
    pub builtin: bool,
    pub eq: Vec<EqBand>,
    pub master_gain_db: f64,
    pub settings: DeviceSettings,
}

#[derive(Serialize, Clone, Debug, PartialEq)]
#[serde(rename_all = "camelCase")]
pub struct ProfileChange {
    pub field: String,
    pub message: String,
}

#[derive(Serialize, Clone, Debug, PartialEq)]
#[serde(rename_all = "camelCase")]
pub struct ProfileDifference {
    pub field: String,
    pub label: String,
    pub a: String,
    pub b: String,
}

#[derive(Serialize, Deserialize, Clone, Debug)]
#[serde(rename_all = "camelCase")]
pub struct ProfileBundle {
    pub schema_version: u32,
    pub app: String,
    pub exported_at: String,
    pub profiles: Vec<SoundProfile>,
    pub active_profile_id: Option<String>,
    #[serde(default)]
    pub device_snapshot: Option<DeviceSnapshot>,
}

#[derive(Serialize, Clone, Debug)]
#[serde(rename_all = "camelCase")]
pub struct ImportResult {
    pub profiles: Vec<SoundProfile>,
    pub active_profile_id: Option<String>,
    pub warnings: Vec<String>,
}

// ---------------------------------------------------------------------------
// Formatierung
// ---------------------------------------------------------------------------

pub fn on_off(value: bool) -> &'static str {
    if value {
        "An"
    } else {
        "Aus"
    }
}

pub fn noise_mode_label(mode: &str) -> &'static str {
    match mode {
        "off" => "Aus",
        "anc" => "ANC (Noise Cancelling)",
        "ambientAware" => "Ambient Aware",
        "talkThru" => "TalkThru",
        _ => "Unbekannt",
    }
}

pub fn smart_av_label(mode: &str) -> &'static str {
    match mode {
        "normal" => "Normal",
        "audio" => "Audio",
        "video" => "Video",
        _ => "Unbekannt",
    }
}

pub fn assistant_label(code: &str) -> &'static str {
    match code {
        "phone" => "Telefon",
        "google" => "Google Assistant",
        "alexa" => "Amazon Alexa",
        "xiaowei" => "Xiaowei",
        _ => "Unbekannt",
    }
}

pub fn voice_aware_level_label(level: u8) -> &'static str {
    match level {
        1 => "Niedrig (1)",
        2 => "Mittel (2)",
        3 => "Hoch (3)",
        _ => "Unbekannt",
    }
}

pub fn balance_label(level: u8) -> String {
    if level == BALANCE_CENTER {
        "Mitte (100)".to_string()
    } else {
        format!("Stufe {level} (100 = Mitte)")
    }
}

pub fn format_gain_db(value: f64) -> String {
    let tenths = (value * 10.0).round();
    if (value * 10.0 - tenths).abs() < 0.001 {
        format!("{value:+.1} dB")
    } else {
        format!("{value:+.2} dB")
    }
}

pub fn settings_summary(settings: &DeviceSettings) -> String {
    format!(
        "{} · Auto-Off {}, {} min · VoiceAware {} · Sprachansagen {}",
        noise_mode_label(&settings.noise_mode),
        on_off(settings.auto_off_enabled),
        settings.auto_off_minutes,
        if settings.voice_aware_enabled {
            voice_aware_level_label(settings.voice_aware_level)
        } else {
            "Aus"
        },
        if settings.spoken_prompts { "Sprachansagen" } else { "Töne" }
    )
}

// ---------------------------------------------------------------------------
// Normalisierung
// ---------------------------------------------------------------------------

fn clamp(value: f64, lo: f64, hi: f64, fallback: f64) -> f64 {
    if value.is_finite() {
        value.max(lo).min(hi)
    } else {
        fallback
    }
}

fn round2(value: f64) -> f64 {
    (value * 100.0).round() / 100.0
}

fn slugify(name: &str) -> String {
    let mut out = String::new();
    let mut last_dash = false;
    for ch in name.chars() {
        if ch.is_ascii_alphanumeric() {
            out.push(ch.to_ascii_lowercase());
            last_dash = false;
        } else if !last_dash && !out.is_empty() {
            out.push('-');
            last_dash = true;
        }
    }
    while out.ends_with('-') {
        out.pop();
    }
    if out.is_empty() {
        "profil".to_string()
    } else {
        out
    }
}

fn change(changes: &mut Vec<ProfileChange>, field: &str, message: impl Into<String>) {
    changes.push(ProfileChange {
        field: field.to_string(),
        message: message.into(),
    });
}

/// Bringt ein Profil in die kanonische Form: zehn Festbänder, Grenzwerte,
/// gültige Auswahlwerte. Liefert das normalisierte Profil und alle Änderungen.
pub fn normalize_profile(input: &SoundProfile) -> (SoundProfile, Vec<ProfileChange>) {
    let mut changes: Vec<ProfileChange> = Vec::new();
    let mut p = input.clone();

    if p.schema_version != SCHEMA_VERSION {
        change(
            &mut changes,
            "schemaVersion",
            format!("Schema-Version auf {SCHEMA_VERSION} gesetzt (war {}).", p.schema_version),
        );
        p.schema_version = SCHEMA_VERSION;
    }

    let name = p.name.trim().to_string();
    if name.is_empty() {
        change(&mut changes, "name", "Leerer Name wurde zu \"Unbenanntes Profil\".");
        p.name = "Unbenanntes Profil".to_string();
    } else if name != p.name {
        change(&mut changes, "name", "Leerzeichen am Namensrand entfernt.");
        p.name = name;
    }

    let description = p.description.trim().to_string();
    if description != p.description {
        change(&mut changes, "description", "Leerzeichen am Beschreibungsrand entfernt.");
        p.description = description;
    }

    let id = p.id.trim().to_string();
    if id.is_empty() {
        let new_id = slugify(&p.name);
        change(&mut changes, "id", format!("Leere ID durch \"{new_id}\" ersetzt."));
        p.id = new_id;
    } else if id != p.id {
        change(&mut changes, "id", "Leerzeichen an der ID entfernt.");
        p.id = id;
    }

    if p.eq.len() != BAND_COUNT {
        change(
            &mut changes,
            "eq",
            format!(
                "EQ auf {BAND_COUNT} Festbänder gebracht (vorher {}).",
                p.eq.len()
            ),
        );
    }

    let mut bands = Vec::with_capacity(BAND_COUNT);
    for i in 0..BAND_COUNT {
        let hz = BAND_FREQUENCIES_HZ[i] as f64;
        match input.eq.get(i) {
            Some(src) => {
                let gain = round2(clamp(src.gain_db, GAIN_MIN_DB, GAIN_MAX_DB, 0.0));
                let q = round2(clamp(src.q, Q_MIN, Q_MAX, 1.0));
                if (src.frequency_hz - hz).abs() > 0.005 || !src.frequency_hz.is_finite() {
                    change(
                        &mut changes,
                        &format!("eq.{i}.frequencyHz"),
                        format!("Band {}: Frequenz auf {hz:.0} Hz festgelegt.", i + 1),
                    );
                }
                if !src.gain_db.is_finite() || (src.gain_db - gain).abs() > 0.0001 {
                    change(
                        &mut changes,
                        &format!("eq.{i}.gainDb"),
                        format!(
                            "Band {} ({hz:.0} Hz): Gain auf {} begrenzt/gerundet.",
                            i + 1,
                            format_gain_db(gain)
                        ),
                    );
                }
                if !src.q.is_finite() || (src.q - q).abs() > 0.0001 {
                    change(
                        &mut changes,
                        &format!("eq.{i}.q"),
                        format!("Band {} ({hz:.0} Hz): Q auf {q:.2} begrenzt/gerundet.", i + 1),
                    );
                }
                bands.push(EqBand {
                    enabled: src.enabled,
                    frequency_hz: hz,
                    gain_db: gain,
                    q,
                });
            }
            None => {
                bands.push(EqBand {
                    enabled: false,
                    frequency_hz: hz,
                    gain_db: 0.0,
                    q: 1.0,
                });
            }
        }
    }
    p.eq = bands;

    let master = round2(clamp(p.master_gain_db, GAIN_MIN_DB, GAIN_MAX_DB, 0.0));
    if !p.master_gain_db.is_finite() || (p.master_gain_db - master).abs() > 0.0001 {
        change(
            &mut changes,
            "masterGainDb",
            format!("Master-Gain auf {} begrenzt/gerundet.", format_gain_db(master)),
        );
    }
    p.master_gain_db = master;

    // Geräteeinstellungen
    if !NOISE_MODES.contains(&p.settings.noise_mode.as_str()) {
        change(
            &mut changes,
            "settings.noiseMode",
            format!(
                "Unbekannter Geräuschmodus \"{}\" durch \"off\" ersetzt.",
                p.settings.noise_mode
            ),
        );
        p.settings.noise_mode = "off".to_string();
    }
    if !AUTO_OFF_OPTIONS_MINUTES.contains(&p.settings.auto_off_minutes) {
        change(
            &mut changes,
            "settings.autoOffMinutes",
            format!(
                "Auto-Off-Zeit {} min ist nicht dokumentiert (30/60/120); auf 30 min gesetzt.",
                p.settings.auto_off_minutes
            ),
        );
        p.settings.auto_off_minutes = AUTO_OFF_OPTIONS_MINUTES[0];
    }
    let va = p
        .settings
        .voice_aware_level
        .clamp(VOICE_AWARE_LEVEL_MIN, VOICE_AWARE_LEVEL_MAX);
    if va != p.settings.voice_aware_level {
        change(
            &mut changes,
            "settings.voiceAwareLevel",
            format!("VoiceAware-Stufe auf {va} begrenzt (gültig: 1–3)."),
        );
        p.settings.voice_aware_level = va;
    }
    if !ASSISTANTS.contains(&p.settings.assistant.as_str()) {
        change(
            &mut changes,
            "settings.assistant",
            format!("Unbekannter Assistent \"{}\" durch \"phone\" ersetzt.", p.settings.assistant),
        );
        p.settings.assistant = "phone".to_string();
    }
    let bal = p.settings.balance_level.clamp(BALANCE_MIN, BALANCE_MAX);
    if bal != p.settings.balance_level {
        change(
            &mut changes,
            "settings.balanceLevel",
            format!("Balance-Stufe auf {bal} begrenzt (gültig: 84–116)."),
        );
        p.settings.balance_level = bal;
    }
    if !SMART_AV_MODES.contains(&p.settings.smart_av_mode.as_str()) {
        change(
            &mut changes,
            "settings.smartAvMode",
            format!(
                "Unbekannter Smart-A/V-Modus \"{}\" durch \"normal\" ersetzt.",
                p.settings.smart_av_mode
            ),
        );
        p.settings.smart_av_mode = "normal".to_string();
    }

    (p, changes)
}

// ---------------------------------------------------------------------------
// Vergleich
// ---------------------------------------------------------------------------

pub fn compare_profiles(a: &SoundProfile, b: &SoundProfile) -> Vec<ProfileDifference> {
    let mut out = Vec::new();
    let mut add = |field: &str, label: String, x: String, y: String| {
        if x != y {
            out.push(ProfileDifference {
                field: field.to_string(),
                label,
                a: x,
                b: y,
            });
        }
    };

    add("name", "Name".into(), a.name.clone(), b.name.clone());
    add(
        "description",
        "Beschreibung".into(),
        a.description.clone(),
        b.description.clone(),
    );
    add(
        "masterGainDb",
        "Master-Gain".into(),
        format_gain_db(a.master_gain_db),
        format_gain_db(b.master_gain_db),
    );

    for i in 0..BAND_COUNT {
        let hz = BAND_FREQUENCIES_HZ[i];
        let (ba, bb) = (a.eq.get(i), b.eq.get(i));
        let en_a = ba.map(|v| v.enabled).unwrap_or(false);
        let en_b = bb.map(|v| v.enabled).unwrap_or(false);
        add(
            &format!("eq.{i}.enabled"),
            format!("{hz} Hz · Band aktiv"),
            on_off(en_a).to_string(),
            on_off(en_b).to_string(),
        );
        let g_a = ba.map(|v| v.gain_db).unwrap_or(0.0);
        let g_b = bb.map(|v| v.gain_db).unwrap_or(0.0);
        add(
            &format!("eq.{i}.gainDb"),
            format!("{hz} Hz · Gain"),
            format_gain_db(g_a),
            format_gain_db(g_b),
        );
        let q_a = ba.map(|v| v.q).unwrap_or(1.0);
        let q_b = bb.map(|v| v.q).unwrap_or(1.0);
        add(
            &format!("eq.{i}.q"),
            format!("{hz} Hz · Q"),
            format!("{q_a:.2}"),
            format!("{q_b:.2}"),
        );
    }

    let sa = &a.settings;
    let sb = &b.settings;
    add(
        "settings.noiseMode",
        "Geräuschmodus".into(),
        noise_mode_label(&sa.noise_mode).into(),
        noise_mode_label(&sb.noise_mode).into(),
    );
    add(
        "settings.autoOffEnabled",
        "Auto-Off aktiv".into(),
        on_off(sa.auto_off_enabled).into(),
        on_off(sb.auto_off_enabled).into(),
    );
    add(
        "settings.autoOffMinutes",
        "Auto-Off-Zeit".into(),
        format!("{} min", sa.auto_off_minutes),
        format!("{} min", sb.auto_off_minutes),
    );
    add(
        "settings.voiceAwareEnabled",
        "VoiceAware aktiv".into(),
        on_off(sa.voice_aware_enabled).into(),
        on_off(sb.voice_aware_enabled).into(),
    );
    add(
        "settings.voiceAwareLevel",
        "VoiceAware-Stufe".into(),
        voice_aware_level_label(sa.voice_aware_level).into(),
        voice_aware_level_label(sb.voice_aware_level).into(),
    );
    add(
        "settings.spokenPrompts",
        "Sprachansagen".into(),
        if sa.spoken_prompts { "Sprachansagen" } else { "Töne" }.into(),
        if sb.spoken_prompts { "Sprachansagen" } else { "Töne" }.into(),
    );
    add(
        "settings.assistant",
        "Assistent".into(),
        assistant_label(&sa.assistant).into(),
        assistant_label(&sb.assistant).into(),
    );
    add(
        "settings.balanceLevel",
        "Balance".into(),
        balance_label(sa.balance_level),
        balance_label(sb.balance_level),
    );
    add(
        "settings.safeSound",
        "SafeSound".into(),
        on_off(sa.safe_sound).into(),
        on_off(sb.safe_sound).into(),
    );
    add(
        "settings.smartAvMode",
        "Smart Audio & Video".into(),
        smart_av_label(&sa.smart_av_mode).into(),
        smart_av_label(&sb.smart_av_mode).into(),
    );

    out
}

// ---------------------------------------------------------------------------
// Beispielprofile
// ---------------------------------------------------------------------------

fn sample(
    id: &str,
    name: &str,
    description: &str,
    gains: [f64; BAND_COUNT],
    master_gain_db: f64,
    settings: DeviceSettings,
) -> SoundProfile {
    SoundProfile {
        schema_version: SCHEMA_VERSION,
        id: id.to_string(),
        name: name.to_string(),
        description: description.to_string(),
        builtin: true,
        eq: (0..BAND_COUNT)
            .map(|i| EqBand {
                enabled: true,
                frequency_hz: BAND_FREQUENCIES_HZ[i] as f64,
                gain_db: gains[i],
                q: 1.0,
            })
            .collect(),
        master_gain_db,
        settings,
    }
}

/// Eingebaute Beispielprofile. Alle sind reine App-Profile; sie beschreiben
/// Soll-Zustände und sind kein Nachweis, dass das Gerät sie speichern kann.
pub fn sample_profiles() -> Vec<SoundProfile> {
    let read_state = DeviceSettings {
        noise_mode: "talkThru".to_string(),
        auto_off_enabled: true,
        auto_off_minutes: 30,
        voice_aware_enabled: true,
        voice_aware_level: 3,
        spoken_prompts: true,
        assistant: "phone".to_string(),
        balance_level: 100,
        safe_sound: false,
        smart_av_mode: "audio".to_string(),
    };
    let profiles = vec![
        sample(
            "builtin-device-read",
            "Gerätestand 21.12.2026 (gelesen)",
            "Aus der Leseprobe vom 21.12.2026 gelesen: EQ-Slot 0 (+4,0/+4,5/+4,5/+3,5/−1,0/0/0/+2,0/+2,0/0 dB), TalkThru, Auto-Off 30 min, VoiceAware High, Sprachansagen, Assistent Telefon, Smart A/V Audio. Gelesener Zustand, kein Werkseinstellungs-Nachweis. Schreibzugriffe sind nicht verifiziert.",
            [4.0, 4.5, 4.5, 3.5, -1.0, 0.0, 0.0, 2.0, 2.0, 0.0],
            0.0,
            read_state,
        ),
        sample(
            "builtin-neutral",
            "Neutral",
            "Flache Kurve, ANC an, ausgewogene Standardwerte.",
            [0.0; BAND_COUNT],
            0.0,
            DeviceSettings::default(),
        ),
        sample(
            "builtin-bass",
            "Bass Boost",
            "Mehr Tiefe bei 32–125 Hz; Mitten bleiben nahezu unverändert.",
            [3.0, 4.0, 3.5, 1.5, 0.5, 0.0, 0.0, 1.0, 1.5, 1.0],
            0.0,
            DeviceSettings {
                auto_off_minutes: 30,
                ..DeviceSettings::default()
            },
        ),
        sample(
            "builtin-voices",
            "Stimmen & Podcasts",
            "Mitten und Präsenz angehoben, Tiefbass abgesenkt.",
            [-1.5, -1.0, 0.0, 1.0, 2.0, 2.5, 2.0, 1.5, 0.5, 0.0],
            0.0,
            DeviceSettings::default(),
        ),
        sample(
            "builtin-details",
            "Höhen & Details",
            "Höhen angehoben, Grundton flach.",
            [0.0, 0.0, 0.5, 0.0, 0.5, 0.5, 1.0, 2.0, 2.5, 2.0],
            0.0,
            DeviceSettings::default(),
        ),
        sample(
            "builtin-quiet-safe",
            "Leise & Sicher",
            "Leiserer Master-Gain, SafeSound an, Ambient Aware statt ANC.",
            [0.0; BAND_COUNT],
            -3.0,
            DeviceSettings {
                noise_mode: "ambientAware".to_string(),
                auto_off_minutes: 120,
                safe_sound: true,
                ..DeviceSettings::default()
            },
        ),
    ];
    profiles
        .into_iter()
        .map(|p| normalize_profile(&p).0)
        .collect()
}

// ---------------------------------------------------------------------------
// Bundle-Export / -Import
// ---------------------------------------------------------------------------

pub fn export_bundle(
    profiles: &[SoundProfile],
    active_profile_id: Option<&str>,
    snapshot: Option<DeviceSnapshot>,
    exported_at: &str,
) -> ProfileBundle {
    let normalized: Vec<SoundProfile> = profiles.iter().map(|p| normalize_profile(p).0).collect();
    let active = active_profile_id
        .map(|s| s.to_string())
        .filter(|id| normalized.iter().any(|p| &p.id == id))
        .or_else(|| normalized.first().map(|p| p.id.clone()));
    ProfileBundle {
        schema_version: SCHEMA_VERSION,
        app: BUNDLE_APP.to_string(),
        exported_at: exported_at.to_string(),
        profiles: normalized,
        active_profile_id: active,
        device_snapshot: snapshot,
    }
}

pub fn import_bundle(json: &str) -> Result<ImportResult, String> {
    let bundle: ProfileBundle = serde_json::from_str(json)
        .map_err(|e| format!("Bundle konnte nicht gelesen werden: {e}"))?;
    if bundle.schema_version != SCHEMA_VERSION {
        return Err(format!(
            "Nicht unterstützte Bundle-Version {} (erwartet: {}).",
            bundle.schema_version, SCHEMA_VERSION
        ));
    }
    if bundle.profiles.is_empty() {
        return Err("Das Bundle enthält keine Profile.".to_string());
    }

    let mut warnings = Vec::new();
    if bundle.app != BUNDLE_APP {
        warnings.push(format!(
            "Bundle stammt von \"{}\" statt \"{BUNDLE_APP}\"; Profile wurden trotzdem gelesen.",
            bundle.app
        ));
    }
    if bundle.device_snapshot.is_some() {
        warnings.push(
            "Der Geräte-Snapshot im Bundle wird beim Import ignoriert; Gerätedaten kommen nur von einer eigenen Leseprobe."
                .to_string(),
        );
    }

    let mut seen: HashSet<String> = HashSet::new();
    let mut profiles = Vec::with_capacity(bundle.profiles.len());
    for raw in &bundle.profiles {
        let (mut p, _changes) = normalize_profile(raw);
        p.builtin = false;
        if seen.contains(&p.id) {
            let mut n = 2;
            let mut candidate = format!("{}-{}", p.id, n);
            while seen.contains(&candidate) {
                n += 1;
                candidate = format!("{}-{}", p.id, n);
            }
            warnings.push(format!(
                "Doppelte Profil-ID \"{}\" im Bundle; zweites Profil heißt jetzt \"{}\".",
                p.id, candidate
            ));
            p.id = candidate;
        }
        seen.insert(p.id.clone());
        profiles.push(p);
    }

    let bundle_had_active = bundle.active_profile_id.is_some();
    let mut active = bundle
        .active_profile_id
        .filter(|id| profiles.iter().any(|p| &p.id == id));
    if active.is_none() && bundle_had_active {
        warnings.push("Aktives Profil des Bundles kam im Bundle nicht vor; es wurde keines gesetzt.".to_string());
    }
    if active.is_none() {
        active = profiles.first().map(|p| p.id.clone());
    }

    Ok(ImportResult {
        profiles,
        active_profile_id: active,
        warnings,
    })
}

// ---------------------------------------------------------------------------
// Tests
// ---------------------------------------------------------------------------

#[cfg(test)]
mod tests {
    use super::*;

    fn raw_profile() -> SoundProfile {
        SoundProfile {
            schema_version: 99,
            id: "  ".to_string(),
            name: "  Mein Profil  ".to_string(),
            description: "  Text  ".to_string(),
            builtin: false,
            eq: vec![
                EqBand { enabled: true, frequency_hz: 30.0, gain_db: 9.0, q: 0.0 },
                EqBand { enabled: true, frequency_hz: 64.0, gain_db: f64::NAN, q: 99.0 },
            ],
            master_gain_db: -20.0,
            settings: DeviceSettings {
                noise_mode: "turbo".to_string(),
                auto_off_enabled: true,
                auto_off_minutes: 45,
                voice_aware_enabled: true,
                voice_aware_level: 9,
                spoken_prompts: false,
                assistant: "alexa".to_string(),
                balance_level: 10,
                safe_sound: true,
                smart_av_mode: "kino".to_string(),
            },
        }
    }

    #[test]
    fn sample_profiles_are_valid_and_stable() {
        let profiles = sample_profiles();
        assert_eq!(profiles.len(), 6);
        for p in &profiles {
            assert!(p.builtin);
            assert_eq!(p.schema_version, SCHEMA_VERSION);
            assert_eq!(p.eq.len(), BAND_COUNT);
            for (i, band) in p.eq.iter().enumerate() {
                assert_eq!(band.frequency_hz, BAND_FREQUENCIES_HZ[i] as f64);
                assert!((GAIN_MIN_DB..=GAIN_MAX_DB).contains(&band.gain_db));
                assert!((Q_MIN..=Q_MAX).contains(&band.q));
            }
            let (again, changes) = normalize_profile(p);
            assert!(changes.is_empty(), "Beispielprofil {} ändert sich: {:?}", p.id, changes);
            assert_eq!(&again, p);
        }
        let mut ids: Vec<&str> = profiles.iter().map(|p| p.id.as_str()).collect();
        ids.sort();
        ids.dedup();
        assert_eq!(ids.len(), profiles.len());
    }

    #[test]
    fn device_read_profile_matches_read_values() {
        let p = sample_profiles().into_iter().find(|p| p.id == "builtin-device-read").unwrap();
        let gains: Vec<f64> = p.eq.iter().map(|b| b.gain_db).collect();
        assert_eq!(gains, vec![4.0, 4.5, 4.5, 3.5, -1.0, 0.0, 0.0, 2.0, 2.0, 0.0]);
        assert!(p.eq.iter().all(|b| b.enabled && b.q == 1.0));
        assert_eq!(p.settings.noise_mode, "talkThru");
        assert_eq!(p.settings.auto_off_minutes, 30);
        assert_eq!(p.settings.voice_aware_level, 3);
        assert_eq!(p.settings.smart_av_mode, "audio");
        assert_eq!(p.master_gain_db, 0.0);
    }

    #[test]
    fn normalize_clamps_and_repairs() {
        let (p, changes) = normalize_profile(&raw_profile());
        assert_eq!(p.schema_version, SCHEMA_VERSION);
        assert_eq!(p.name, "Mein Profil");
        assert_eq!(p.description, "Text");
        assert_eq!(p.id, "mein-profil");
        assert_eq!(p.eq.len(), BAND_COUNT);
        assert_eq!(p.eq[0].frequency_hz, 32.0);
        assert_eq!(p.eq[0].gain_db, 6.0);
        assert_eq!(p.eq[0].q, 0.3);
        assert_eq!(p.eq[1].gain_db, 0.0);
        assert_eq!(p.eq[1].q, 10.0);
        assert_eq!(p.eq[2].frequency_hz, 125.0);
        assert!(!p.eq[2].enabled);
        assert_eq!(p.master_gain_db, -6.0);
        assert_eq!(p.settings.noise_mode, "off");
        assert_eq!(p.settings.auto_off_minutes, 30);
        assert_eq!(p.settings.voice_aware_level, 3);
        assert_eq!(p.settings.assistant, "phone");
        assert_eq!(p.settings.balance_level, 84);
        assert_eq!(p.settings.smart_av_mode, "normal");
        assert!(!changes.is_empty());
        // Zweite Normalisierung ist ein No-Op.
        let (again, more) = normalize_profile(&p);
        assert!(more.is_empty());
        assert_eq!(again, p);
    }

    #[test]
    fn compare_finds_differences_and_none_for_equal() {
        let profiles = sample_profiles();
        let neutral = profiles.iter().find(|p| p.id == "builtin-neutral").unwrap();
        assert!(compare_profiles(neutral, neutral).is_empty());
        let bass = profiles.iter().find(|p| p.id == "builtin-bass").unwrap();
        let diffs = compare_profiles(neutral, bass);
        assert!(diffs.iter().any(|d| d.field == "eq.0.gainDb"));
        assert!(diffs.iter().any(|d| d.field == "eq.1.gainDb"));
        assert!(diffs.iter().any(|d| d.field == "settings.autoOffMinutes"));
        assert!(!diffs.iter().any(|d| d.field == "settings.noiseMode"));
        let gain = diffs.iter().find(|d| d.field == "eq.0.gainDb").unwrap();
        assert_eq!(gain.a, "+0.0 dB");
        assert_eq!(gain.b, "+3.0 dB");
    }

    #[test]
    fn export_import_roundtrip() {
        let profiles = sample_profiles();
        let bundle = export_bundle(&profiles, Some("builtin-bass"), None, "2026-12-22T10:00:00Z");
        assert_eq!(bundle.schema_version, SCHEMA_VERSION);
        assert_eq!(bundle.active_profile_id.as_deref(), Some("builtin-bass"));
        let json = serde_json::to_string(&bundle).unwrap();
        let result = import_bundle(&json).unwrap();
        assert_eq!(result.profiles.len(), profiles.len());
        assert_eq!(result.active_profile_id.as_deref(), Some("builtin-bass"));
        assert!(result.warnings.is_empty());
        assert!(result.profiles.iter().all(|p| !p.builtin));
        assert_eq!(result.profiles[1].eq, profiles[1].eq);
        // Unbekannter aktiver Eintrag wird verworfen.
        let bundle = export_bundle(&profiles, Some("gibt-es-nicht"), None, "x");
        assert_eq!(bundle.active_profile_id.as_deref(), Some(profiles[0].id.as_str()));
    }

    #[test]
    fn import_rejects_wrong_version_empty_and_dedupes_ids() {
        assert!(import_bundle("kein json").is_err());
        let mut bundle = export_bundle(&sample_profiles(), None, None, "x");
        bundle.profiles.clear();
        assert!(import_bundle(&serde_json::to_string(&bundle).unwrap()).is_err());

        let neutral = sample_profiles().into_iter().find(|p| p.id == "builtin-neutral").unwrap();
        let mut bundle = export_bundle(&[neutral.clone()], Some("builtin-neutral"), None, "x");
        bundle.schema_version = 2;
        let err = import_bundle(&serde_json::to_string(&bundle).unwrap()).unwrap_err();
        assert!(err.contains("Bundle-Version 2"));

        let mut bundle = export_bundle(&[neutral.clone()], Some("builtin-neutral"), None, "x");
        bundle.profiles.push(neutral);
        let result = import_bundle(&serde_json::to_string(&bundle).unwrap()).unwrap();
        assert_eq!(result.profiles.len(), 2);
        assert_eq!(result.profiles[0].id, "builtin-neutral");
        assert_eq!(result.profiles[1].id, "builtin-neutral-2");
        assert_eq!(result.warnings.len(), 1);
    }
}
