//! Decoder für Geräte-Snapshots des JBL Tune 777NC (Airoha RACE, AB1568-Familie).
//!
//! Eingabe sind die Payloads der Antworten/Indications je Leseplan-Schlüssel
//! (Hex, ohne Rahmenkopf). Der Decoder kennt nur die 30 dokumentierten
//! Lesezugriffe aus `protocol::read_plan`.

use crate::protocol::{hex_to_bytes, read_plan};
use serde::{Deserialize, Serialize};
use serde_json::Value;
use std::collections::{BTreeMap, HashMap};

pub type Replies = BTreeMap<String, Vec<Vec<u8>>>;

// ---------------------------------------------------------------------------
// Datenstrukturen (JSON namensgleich in Swift)
// ---------------------------------------------------------------------------

#[derive(Serialize, Deserialize, Clone, Debug, PartialEq)]
#[serde(rename_all = "camelCase")]
pub struct NoiseState {
    pub filter: u8,
    /// "off" | "anc" | "ambientAware" | "talkThru" | "unknown"
    pub label: String,
    pub label_text: String,
    pub anc_level: Option<u16>,
    pub aa_level: Option<u16>,
}

#[derive(Serialize, Deserialize, Clone, Debug, PartialEq)]
#[serde(rename_all = "camelCase")]
pub struct AutoOffState {
    pub enabled: bool,
    pub seconds: u32,
    pub minutes: u32,
    pub minutes_label: String,
    /// Zwei Records im Antwortpayload stimmen überein (am Gerät: ja).
    pub consistent: bool,
}

#[derive(Serialize, Deserialize, Clone, Debug, PartialEq)]
#[serde(rename_all = "camelCase")]
pub struct VoiceAwareState {
    pub enabled: bool,
    pub level: u8,
    pub level_label: String,
}

#[derive(Serialize, Deserialize, Clone, Debug, PartialEq)]
#[serde(rename_all = "camelCase")]
pub struct PromptsState {
    pub spoken: bool,
    pub raw: u8,
    pub label: String,
}

#[derive(Serialize, Deserialize, Clone, Debug, PartialEq)]
#[serde(rename_all = "camelCase")]
pub struct AssistantState {
    pub raw: u8,
    /// "phone" | "google" | "alexa" | "xiaowei" | "unknown"
    pub code: String,
    pub label: String,
}

#[derive(Serialize, Deserialize, Clone, Debug, PartialEq)]
#[serde(rename_all = "camelCase")]
pub struct SmartAvState {
    pub key: u16,
    pub aac: u16,
    pub sbc: u16,
    pub latency1: u32,
    pub latency2: u32,
    /// "normal" | "audio" | "video" | "custom"
    pub profile: String,
    pub profile_label: String,
    pub matches_documented: bool,
}

#[derive(Serialize, Deserialize, Clone, Debug, PartialEq)]
#[serde(rename_all = "camelCase")]
pub struct BalanceState {
    pub on: bool,
    pub level: u8,
    pub centered: bool,
    pub label: String,
}

#[derive(Serialize, Deserialize, Clone, Debug, PartialEq, Eq)]
#[serde(rename_all = "camelCase")]
pub struct EqGroupEntry {
    pub kind: u16,
    /// NV-Schlüssel als Text, z. B. "0xE410".
    pub key: String,
}

#[derive(Serialize, Deserialize, Clone, Debug, PartialEq)]
#[serde(rename_all = "camelCase")]
pub struct EqGroup {
    /// 1-basierte Position im Subset.
    pub index: u8,
    pub entries: Vec<EqGroupEntry>,
    pub record_key: String,
    pub custom_slot: Option<u8>,
    pub preset: bool,
    /// Airoha-Kategorie: Preset = Gruppenposition (1…), Custom = 101 + Slot.
    pub category: u32,
}

#[derive(Serialize, Deserialize, Clone, Debug, PartialEq)]
#[serde(rename_all = "camelCase")]
pub struct EqBandUi {
    pub enabled: bool,
    pub band_type: u8,
    pub frequency_hz: f64,
    pub gain_db: f64,
    pub bandwidth_hz: f64,
    pub q: f64,
}

#[derive(Serialize, Deserialize, Clone, Debug, PartialEq)]
#[serde(rename_all = "camelCase")]
pub struct EqExtra {
    pub category: i32,
    pub payload_id: i32,
    pub sample_rate_hz: i32,
    pub band_count: u16,
    pub master_gain_db: f64,
    /// "preset" | "custom" | "unknown"
    pub category_kind: String,
    pub category_label: String,
}

#[derive(Serialize, Deserialize, Clone, Debug, PartialEq)]
#[serde(rename_all = "camelCase")]
pub struct CustomSlot {
    pub slot: u8,
    pub ui_present: bool,
    pub rescale_flag: Option<u8>,
    pub bands: Vec<EqBandUi>,
    pub extra: Option<EqExtra>,
    pub peak_db: Option<f64>,
    pub listed_in_subset: bool,
    pub group_index: Option<u8>,
    pub active: bool,
    /// "preset" | "custom" | "unknown" | "none"
    pub category_kind: String,
    pub category_label: String,
}

#[derive(Serialize, Deserialize, Clone, Debug, PartialEq)]
#[serde(rename_all = "camelCase")]
pub struct EqState {
    pub audio_path_key: Option<String>,
    pub audio_path_entries: Vec<EqGroupEntry>,
    pub subset_key: Option<String>,
    pub groups: Vec<EqGroup>,
    pub running_group: Option<u8>,
    pub running_custom_slot: Option<u8>,
    pub custom_slots: Vec<CustomSlot>,
}

#[derive(Serialize, Deserialize, Clone, Debug, PartialEq)]
#[serde(rename_all = "camelCase")]
pub struct DeviceSnapshot {
    /// "evidence" | "live" | "sample"
    pub source: String,
    pub captured_at: String,
    pub chip: Option<String>,
    pub chip_family: Option<String>,
    pub nvdm_version: Option<u32>,
    pub model_prefix: Option<String>,
    pub model_name_field: Option<String>,
    pub firmware: Option<String>,
    pub battery_percent: Option<u8>,
    pub battery_role: Option<u8>,
    pub noise: Option<NoiseState>,
    pub aa_level: Option<u16>,
    pub auto_off: Option<AutoOffState>,
    pub voice_aware: Option<VoiceAwareState>,
    pub prompts: Option<PromptsState>,
    pub assistant: Option<AssistantState>,
    pub smart_av: Option<SmartAvState>,
    pub balance: Option<BalanceState>,
    pub safe_sound: Option<bool>,
    pub eq: EqState,
    pub warnings: Vec<String>,
    pub missing: Vec<String>,
}

// ---------------------------------------------------------------------------
// Kleine Helfer
// ---------------------------------------------------------------------------

fn u16_at(d: &[u8], at: usize) -> Option<u16> {
    if at + 2 <= d.len() {
        Some(u16::from_le_bytes([d[at], d[at + 1]]))
    } else {
        None
    }
}

fn u32_at(d: &[u8], at: usize) -> Option<u32> {
    if at + 4 <= d.len() {
        Some(u32::from_le_bytes([d[at], d[at + 1], d[at + 2], d[at + 3]]))
    } else {
        None
    }
}

fn i32_at(d: &[u8], at: usize) -> Option<i32> {
    u32_at(d, at).map(|v| v as i32)
}

fn key_str(key: u16) -> String {
    format!("0x{:04X}", key)
}

fn trim_nul(bytes: &[u8]) -> String {
    let end = bytes.iter().position(|&b| b == 0).unwrap_or(bytes.len());
    String::from_utf8_lossy(&bytes[..end]).trim().to_string()
}

fn pick<T>(replies: &Replies, key: &str, f: impl Fn(&[u8]) -> Option<T>) -> Option<T> {
    replies.get(key)?.iter().find_map(|p| f(p))
}

/// NV-Antwort (ID 0A00): `[Länge u16][Daten]`, kein Statusbyte.
fn nv_data(p: &[u8]) -> Option<Vec<u8>> {
    if p.len() < 2 {
        return None;
    }
    let n = u16_at(p, 0)? as usize;
    let avail = p.len() - 2;
    let take = n.min(avail);
    Some(p[2..2 + take].to_vec())
}

fn nv(replies: &Replies, key: &str) -> Option<Vec<u8>> {
    pick(replies, key, nv_data)
}

/// Modul-Antwort (ID 0901): `[Modul u16][Status][Daten]`.
fn mmi_data(p: &[u8]) -> Option<&[u8]> {
    if p.len() >= 3 && p[2] == 0 {
        Some(&p[3..])
    } else {
        None
    }
}

fn mmi(replies: &Replies, key: &str) -> Option<Vec<u8>> {
    pick(replies, key, |p| mmi_data(p).map(|d| d.to_vec()))
}

/// Config-Antwort (ID 2C83): `[Status][Modul u16][Daten]`.
fn config_data(p: &[u8]) -> Option<&[u8]> {
    if p.len() >= 3 && p[0] == 0 {
        Some(&p[3..])
    } else {
        None
    }
}

fn config(replies: &Replies, key: &str) -> Option<Vec<u8>> {
    pick(replies, key, |p| config_data(p).map(|d| d.to_vec()))
}

/// Einfache Antwort: `[Status][Daten]`.
fn simple_data(p: &[u8]) -> Option<&[u8]> {
    if !p.is_empty() && p[0] == 0 {
        Some(&p[1..])
    } else {
        None
    }
}

fn fmt_level(level: u8) -> String {
    match level {
        1 => "Niedrig (1)".to_string(),
        2 => "Mittel (2)".to_string(),
        3 => "Hoch (3)".to_string(),
        other => format!("Unbekannt ({other})"),
    }
}

pub fn chip_family_of(chip: &str) -> &'static str {
    let n = chip.to_uppercase();
    if n.contains("AB1562") || n.contains("AB1563") {
        "AB1562"
    } else if n.starts_with("AB158") || n.starts_with("AB157") || n.starts_with("MT283") {
        "AB158X"
    } else if n.contains("AB1565") || n.contains("AB1568") || n.starts_with("MT") {
        "AB1568"
    } else {
        "AB155X"
    }
}

/// Dokumentierte Smart-A/V-Werte laut PairFree-Gerätedatei (777NC):
/// [Wert 1 u16, Wert 2 u16, Latenz 1 u32, Latenz 2 u32].
pub const DOCUMENTED_SMART_AV: [(&str, &str, [u32; 4]); 3] = [
    ("normal", "Normal", [256, 46, 150, 250]),
    ("audio", "Audio", [256, 53, 150, 250]),
    ("video", "Video", [197, 46, 100, 250]),
];

// ---------------------------------------------------------------------------
// Einzeldecoder
// ---------------------------------------------------------------------------

fn parse_firmware(p: &[u8]) -> Option<(String, Option<u8>)> {
    if p.len() < 3 || p[0] != 0 {
        return None;
    }
    let role = p[1];
    let n = p[2] as usize;
    if n < 3 || p.len() < 3 + n {
        return None;
    }
    let text = String::from_utf8_lossy(&p[3..3 + n]).to_string();
    if text.is_empty() || !text.chars().all(|c| c.is_ascii_graphic()) {
        return None;
    }
    Some((text, Some(role)))
}

fn parse_battery(p: &[u8]) -> Option<(u8, u8)> {
    if p.len() >= 3 && p[0] == 0 && p[2] <= 100 {
        Some((p[2], p[1]))
    } else {
        None
    }
}

fn parse_noise(d: &[u8]) -> Option<NoiseState> {
    let filter = *d.first()?;
    let label = match filter {
        0 => "off",
        1 | 2 => "anc",
        9 => "ambientAware",
        10 => "talkThru",
        _ => "unknown",
    };
    let label_text = match label {
        "off" => "Aus",
        "anc" => "ANC (Noise Cancelling)",
        "ambientAware" => "Ambient Aware",
        "talkThru" => "TalkThru",
        _ => "Unbekannter Filter",
    };
    Some(NoiseState {
        filter,
        label: label.to_string(),
        label_text: label_text.to_string(),
        anc_level: if d.len() >= 3 { u16_at(d, 1) } else { None },
        aa_level: None,
    })
}

fn parse_auto_off(d: &[u8]) -> Option<AutoOffState> {
    if d.len() < 4 {
        return None;
    }
    let enabled = u16_at(d, 0)? != 0;
    let seconds = u16_at(d, 2)? as u32;
    let mut consistent = true;
    if d.len() >= 8 {
        let second_on = u16_at(d, 4)? != 0;
        let second_seconds = u16_at(d, 6)? as u32;
        consistent = second_on == enabled && second_seconds == seconds;
    }
    let minutes = seconds / 60;
    Some(AutoOffState {
        enabled,
        seconds,
        minutes,
        minutes_label: if enabled {
            format!("{minutes} min")
        } else {
            format!("Aus ({minutes} min gespeichert)")
        },
        consistent,
    })
}

fn parse_eq_ui(d: &[u8]) -> (Option<u8>, Vec<EqBandUi>) {
    if d.len() < 5 {
        return (None, Vec::new());
    }
    let rescale = Some(d[0]);
    let mut bands = Vec::new();
    let mut at = 5usize;
    while at + 18 <= d.len() && bands.len() < 10 {
        bands.push(EqBandUi {
            enabled: d[at] == 1,
            band_type: d[at + 1],
            frequency_hz: i32_at(d, at + 2).unwrap_or(0) as f64 / 100.0,
            gain_db: i32_at(d, at + 6).unwrap_or(0) as f64 / 100.0,
            bandwidth_hz: i32_at(d, at + 10).unwrap_or(0) as f64 / 100.0,
            q: i32_at(d, at + 14).unwrap_or(0) as f64 / 100.0,
        });
        at += 18;
    }
    (rescale, bands)
}

fn parse_eq_extra(d: &[u8]) -> Option<EqExtra> {
    if d.len() < 18 {
        return None;
    }
    let category = i32_at(d, 0)?;
    let (kind, label) = match category {
        101..=104 | 230 => ("custom", format!("Eigenes Profil (Airoha-Kategorie {category})")),
        1..=100 => ("preset", format!("Preset (Airoha-Kategorie {category})")),
        other => ("unknown", format!("Unbekannte Kategorie {other}")),
    };
    Some(EqExtra {
        category,
        payload_id: i32_at(d, 4)?,
        sample_rate_hz: i32_at(d, 8)?,
        band_count: u16_at(d, 12)?,
        master_gain_db: i32_at(d, 14)? as f64 / 100.0,
        category_kind: kind.to_string(),
        category_label: label,
    })
}

fn parse_eq_path(d: &[u8]) -> (Vec<EqGroupEntry>, Option<u16>) {
    let mut entries = Vec::new();
    let mut subset = None;
    if d.len() < 2 {
        return (entries, subset);
    }
    let count = u16_at(d, 0).unwrap_or(0) as usize;
    for i in 0..count {
        let at = 2 + i * 4;
        if at + 4 > d.len() {
            break;
        }
        let kind = u16_at(d, at).unwrap_or(0);
        let key = u16_at(d, at + 2).unwrap_or(0);
        entries.push(EqGroupEntry {
            kind,
            key: key_str(key),
        });
        if kind == 0 && subset.is_none() {
            subset = Some(key);
        }
    }
    (entries, subset)
}

fn parse_eq_subset(d: &[u8]) -> Vec<EqGroup> {
    let mut groups = Vec::new();
    if d.len() < 2 {
        return groups;
    }
    let count = u16_at(d, 0).unwrap_or(0) as usize;
    let mut at = 2usize;
    const COEF_BASE_V3: i32 = 0xE410;
    const CUSTOM_OFFSET: i32 = 28;
    for gi in 0..count {
        if at + 2 > d.len() {
            break;
        }
        let n = u16_at(d, at).unwrap_or(0) as usize;
        let mut entries = Vec::new();
        for j in 0..n {
            let e = at + 2 + j * 4;
            if e + 4 > d.len() {
                break;
            }
            let kind = u16_at(d, e).unwrap_or(0);
            let key = u16_at(d, e + 2).unwrap_or(0);
            entries.push(EqGroupEntry {
                kind,
                key: key_str(key),
            });
        }
        // PairFree (JblAirohaEq.records) nimmt den Schlüssel des ersten Eintrags.
        let record_key = entries.first().and_then(|e| {
            u16::from_str_radix(e.key.trim_start_matches("0x"), 16).ok()
        }).unwrap_or(0);
        let custom = record_key as i32 - COEF_BASE_V3 - CUSTOM_OFFSET;
        let custom_slot = if (0..=3).contains(&custom) {
            Some(custom as u8)
        } else {
            None
        };
        let index = (gi + 1) as u8;
        let category = match custom_slot {
            Some(slot) => 101 + slot as u32,
            None => index as u32,
        };
        groups.push(EqGroup {
            index,
            entries,
            record_key: key_str(record_key),
            custom_slot,
            preset: custom_slot.is_none(),
            category,
        });
        at += 2 + n * 4;
        if at > d.len() && gi + 1 < count {
            break;
        }
    }
    groups
}

// ---------------------------------------------------------------------------
// Hauptdecoder
// ---------------------------------------------------------------------------

fn empty_eq() -> EqState {
    EqState {
        audio_path_key: None,
        audio_path_entries: Vec::new(),
        subset_key: None,
        groups: Vec::new(),
        running_group: None,
        running_custom_slot: None,
        custom_slots: Vec::new(),
    }
}

pub fn decode(replies: &Replies, source: &str, captured_at: &str) -> DeviceSnapshot {
    let mut warnings: Vec<String> = Vec::new();

    // Identität
    let chip = nv(replies, "chip").map(|d| trim_nul(&d)).filter(|s| !s.is_empty());
    let chip_family = chip.as_deref().map(|c| chip_family_of(c).to_string());
    let nvdm_version = nv(replies, "nvdmVersion").and_then(|d| d.first().map(|b| *b as u32));
    let (model_prefix, model_name_field) = match nv(replies, "model") {
        Some(d) if !d.is_empty() => {
            let prefix = if d.len() >= 20 { trim_nul(&d[0..20]) } else { String::new() };
            let code = if d.len() > 20 { trim_nul(&d[20..d.len().min(40)]) } else { String::new() };
            (
                if prefix.is_empty() { None } else { Some(prefix) },
                if code.is_empty() { None } else { Some(code) },
            )
        }
        _ => (None, None),
    };
    let (firmware, firmware_role) = match pick(replies, "firmware", parse_firmware) {
        Some((text, role)) => (Some(text), role),
        None => (None, None),
    };
    let _ = firmware_role;
    let (battery_percent, battery_role) = match pick(replies, "battery", parse_battery) {
        Some((percent, role)) => (Some(percent), Some(role)),
        None => (None, None),
    };

    // Geräuschmodus
    let aa_level = mmi(replies, "aaLevel").and_then(|d| if d.len() >= 2 { u16_at(&d, 0) } else { None });
    let noise = mmi(replies, "noise").and_then(|d| parse_noise(&d)).map(|mut n| {
        n.aa_level = aa_level;
        n
    });
    if noise.is_none() && aa_level.is_some() {
        warnings.push("Ambient-Aware-Level gelesen, aber kein Geräuschmodus (Modul 5).".to_string());
    }

    // Einstellungen
    let auto_off = config(replies, "autoOff").and_then(|d| parse_auto_off(&d));
    if let Some(a) = &auto_off {
        if !a.consistent {
            warnings.push(
                "Auto-Off: Die zwei Records in der Antwort sind unterschiedlich; es wird der erste gezeigt."
                    .to_string(),
            );
        }
        if a.enabled && !crate::profile::AUTO_OFF_OPTIONS_MINUTES.contains(&a.minutes) {
            warnings.push(format!(
                "Auto-Off: {} min sind nicht als dokumentierte Option (30/60/120 min) hinterlegt.",
                a.minutes
            ));
        }
    }

    let va_enabled = config(replies, "voiceAwareSwitch").and_then(|d| d.first().map(|b| *b != 0));
    let va_level = config(replies, "voiceAwareLevel")
        .and_then(|d| if d.len() >= 2 { u16_at(&d, 0) } else { None })
        .map(|v| if v > 255 { 255 } else { v as u8 });
    let voice_aware = match (va_enabled, va_level) {
        (Some(enabled), level) => Some(VoiceAwareState {
            enabled,
            level: level.unwrap_or(0),
            level_label: level.map(fmt_level).unwrap_or_else(|| "Nicht gelesen".to_string()),
        }),
        (None, _) => None,
    };

    let prompts = config(replies, "prompts").and_then(|d| {
        let raw = *d.first()?;
        let spoken = match raw {
            0 => true,
            255 => false,
            _ => {
                return None;
            }
        };
        Some(PromptsState {
            spoken,
            raw,
            label: if spoken { "Sprachansagen" } else { "Töne" }.to_string(),
        })
    });
    if prompts.is_none() && replies.contains_key("prompts") {
        warnings.push("Sprachansagen: Antwortwert war weder 0 (gesprochen) noch 255 (Töne).".to_string());
    }

    let assistant = nv(replies, "assistant").and_then(|d| {
        let raw = *d.first()?;
        let (code, label) = match raw {
            0xFF => ("phone", "Telefon"),
            0x01 => ("google", "Google Assistant"),
            0x00 => ("alexa", "Amazon Alexa"),
            0x02 => ("xiaowei", "Xiaowei"),
            _ => ("unknown", "Unbekannter Assistent"),
        };
        Some(AssistantState {
            raw,
            code: code.to_string(),
            label: label.to_string(),
        })
    });

    let smart_av = pick(replies, "smartAv", |p| {
        let d = simple_data(p)?;
        if d.len() < 14 {
            return None;
        }
        let key = u16_at(d, 0)?;
        let aac = u16_at(d, 2)?;
        let sbc = u16_at(d, 4)?;
        let latency1 = u32_at(d, 6)?;
        let latency2 = u32_at(d, 10)?;
        let found = DOCUMENTED_SMART_AV
            .iter()
            .find(|(_, _, v)| *v == [aac as u32, sbc as u32, latency1, latency2]);
        let (profile, label, matches) = match found {
            Some((id, text, _)) => (*id, *text, true),
            None => ("custom", "Abweichende Werte", false),
        };
        Some(SmartAvState {
            key,
            aac,
            sbc,
            latency1,
            latency2,
            profile: profile.to_string(),
            profile_label: label.to_string(),
            matches_documented: matches,
        })
    });

    let balance = pick(replies, "balance", |p| {
        let d = simple_data(p)?;
        if d.len() < 2 {
            return None;
        }
        let on = d[0] != 0;
        let level = d[1];
        let centered = level == crate::profile::BALANCE_CENTER;
        let label = if centered {
            "Mitte (100)".to_string()
        } else {
            format!("Stufe {level} (100 = Mitte)")
        };
        Some(BalanceState {
            on,
            level,
            centered,
            label,
        })
    });

    let safe_sound = pick(replies, "safeSound", |p| {
        let d = simple_data(p)?;
        d.first().map(|b| *b != 0)
    });

    // Equalizer
    let mut eq = empty_eq();
    if let Some(path) = nv(replies, "eqPath") {
        let (entries, subset_key) = parse_eq_path(&path);
        eq.audio_path_key = Some("0xE401".to_string());
        eq.audio_path_entries = entries;
        eq.subset_key = subset_key.map(key_str);
    }
    if let Some(subset) = nv(replies, "eqSubset") {
        eq.groups = parse_eq_subset(&subset);
    }
    eq.running_group = mmi(replies, "eqRunning").and_then(|d| d.first().copied());
    if let Some(run) = eq.running_group {
        eq.running_custom_slot = eq
            .groups
            .iter()
            .find(|g| g.index == run)
            .and_then(|g| g.custom_slot);
    }

    let mut slots = Vec::with_capacity(4);
    for slot in 0..4u8 {
        let ui_key = format!("eqUi{slot}");
        let extra_key = format!("eqExtra{slot}");
        let peak_key = format!("eqPeak{slot}");
        let ui = nv(replies, &ui_key);
        let extra = nv(replies, &extra_key).and_then(|d| parse_eq_extra(&d));
        let peak = nv(replies, &peak_key).and_then(|d| {
            if d.len() >= 4 {
                i32_at(&d, 0).map(|v| v as f64 / 100.0)
            } else {
                None
            }
        });
        let (rescale_flag, bands, ui_present) = match ui {
            Some(d) if d.len() >= 5 => {
                let (r, b) = parse_eq_ui(&d);
                (r, b, true)
            }
            _ => (None, Vec::new(), false),
        };
        let group = eq.groups.iter().find(|g| g.custom_slot == Some(slot));
        let (category_kind, category_label) = match &extra {
            Some(x) => (x.category_kind.clone(), x.category_label.clone()),
            None => ("none".to_string(), "Nicht gelesen".to_string()),
        };
        slots.push(CustomSlot {
            slot,
            ui_present,
            rescale_flag,
            bands,
            extra,
            peak_db: peak,
            listed_in_subset: group.is_some(),
            group_index: group.map(|g| g.index),
            active: group.is_some() && eq.running_group == group.map(|g| g.index),
            category_kind,
            category_label,
        });
    }
    eq.custom_slots = slots;

    // Nicht beantwortete oder fehlgeschlagene Leseanfragen
    let mut missing: Vec<String> = Vec::new();
    {
        let mut mark = |cond: bool, key: &str| {
            if cond {
                missing.push(key.to_string());
            }
        };
        mark(chip.is_none(), "chip");
        mark(nvdm_version.is_none(), "nvdmVersion");
        mark(model_name_field.is_none(), "model");
        mark(firmware.is_none(), "firmware");
        mark(battery_percent.is_none(), "battery");
        mark(noise.is_none(), "noise");
        mark(aa_level.is_none(), "aaLevel");
        mark(auto_off.is_none(), "autoOff");
        mark(va_enabled.is_none(), "voiceAwareSwitch");
        mark(va_level.is_none(), "voiceAwareLevel");
        mark(prompts.is_none(), "prompts");
        mark(assistant.is_none(), "assistant");
        mark(smart_av.is_none(), "smartAv");
        mark(balance.is_none(), "balance");
        mark(safe_sound.is_none(), "safeSound");
        mark(nv(replies, "eqPath").is_none(), "eqPath");
        mark(nv(replies, "eqSubset").is_none(), "eqSubset");
        mark(eq.running_group.is_none(), "eqRunning");
        for slot in &eq.custom_slots {
            mark(!slot.ui_present, &format!("eqUi{}", slot.slot));
            mark(slot.extra.is_none(), &format!("eqExtra{}", slot.slot));
            mark(
                nv(replies, &format!("eqPeak{}", slot.slot)).is_none(),
                &format!("eqPeak{}", slot.slot),
            );
        }
    }

    if !eq.groups.is_empty() {
        let custom_listed: Vec<u8> = eq
            .groups
            .iter()
            .filter_map(|g| g.custom_slot)
            .collect();
        let all_custom_listed = (0..4u8).all(|s| custom_listed.contains(&s));
        let with_ui: Vec<u8> = eq
            .custom_slots
            .iter()
            .filter(|s| s.ui_present)
            .map(|s| s.slot)
            .collect();
        if !with_ui.is_empty() && !all_custom_listed {
            let listed_txt = if custom_listed.is_empty() {
                "keinen Custom-Slot".to_string()
            } else {
                format!(
                    "Slot {}",
                    custom_listed.iter().map(|s| s.to_string()).collect::<Vec<_>>().join(", ")
                )
            };
            warnings.push(format!(
                "EQ-Subset listet {listed_txt} als Custom-Gruppe. Slots 1–3 sind nicht als eigene Gruppe registriert; es gibt keinen Nachweis für mehrere geräteeigene Profile."
            ));
        }
        if eq.running_custom_slot.is_some() {
            warnings.push(
                "EQ-Bandwerte und Q des laufenden Custom-Slots wurden nur gelesen. Schreibzugriffe auf das Gerät sind nicht verifiziert."
                    .to_string(),
            );
        }
    }
    if let Some(slot) = &eq.custom_slots.iter().find(|s| s.active).cloned() {
        if let Some(extra) = &slot.extra {
            if extra.band_count as usize != slot.bands.len() && slot.ui_present {
                warnings.push(format!(
                    "EQ-Slot {}: Extra-Daten nennen {} Bänder, UI-Daten enthalten {} Bänder.",
                    slot.slot,
                    extra.band_count,
                    slot.bands.len()
                ));
            }
        }
    }
    if let Some(n) = &noise {
        if !matches!(n.label.as_str(), "anc" | "ambientAware" | "talkThru" | "off") {
            warnings.push(format!(
                "Geräuschmodus: Filter {} ist keinem bekannten Modus zugeordnet.",
                n.filter
            ));
        }
    }
    if let Some(s) = &smart_av {
        if !s.matches_documented {
            warnings.push(format!(
                "Smart A/V: Werte [{}, {}, {}, {}] entsprechen keinem dokumentierten Modus (Normal/Audio/Video).",
                s.aac, s.sbc, s.latency1, s.latency2
            ));
        }
    }
    if let Some(b) = &balance {
        if b.level < crate::profile::BALANCE_MIN || b.level > crate::profile::BALANCE_MAX {
            warnings.push(format!("Balance-Stufe {} liegt außerhalb 84–116.", b.level));
        }
    }
    if !missing.is_empty() {
        warnings.push(format!("Nicht beantwortete Leseanfragen: {}.", missing.join(", ")));
    }
    if auto_off.is_some() && voice_aware.is_some() && noise.as_ref().map(|n| n.label == "talkThru").unwrap_or(false) {
        warnings.push(
            "Schreibbefehle für Geräuschmodus, Auto-Off, VoiceAware, Sprachansagen, Assistent, Smart A/V, Balance und SafeSound sind dokumentiert, aber am 777NC nicht getestet. TuneDeck sperrt alles Schreiben."
                .to_string(),
        );
    }

    let auto_off_warn = auto_off.as_ref().map(|a| a.minutes).unwrap_or(0);
    let _ = auto_off_warn;

    DeviceSnapshot {
        source: source.to_string(),
        captured_at: captured_at.to_string(),
        chip,
        chip_family,
        nvdm_version,
        model_prefix,
        model_name_field,
        firmware,
        battery_percent,
        battery_role,
        noise,
        aa_level,
        auto_off,
        voice_aware,
        prompts,
        assistant,
        smart_av,
        balance,
        safe_sound,
        eq,
        warnings,
        missing,
    }
}

// ---------------------------------------------------------------------------
// Evidenz- und JSON-Eingaben
// ---------------------------------------------------------------------------

fn normalize_hex_key(text: &str) -> String {
    hex_to_bytes(text)
        .map(|b| {
            b.iter()
                .map(|x| format!("{:02X}", x))
                .collect::<Vec<_>>()
                .join(" ")
        })
        .unwrap_or_else(|| text.trim().to_uppercase())
}

/// Liest die Payloads je Leseplan-Schlüssel aus einem Evidenz-JSON (Format der Leseprobe).
pub fn evidence_payloads(evidence_json: &str) -> Result<(Replies, String), String> {
    let value: Value = serde_json::from_str(evidence_json)
        .map_err(|e| format!("Evidenz-JSON konnte nicht gelesen werden: {e}"))?;
    decode_evidence_value(&value)
}

fn decode_evidence_value(value: &Value) -> Result<(Replies, String), String> {
    let plan = read_plan();
    let mut by_frame: HashMap<String, String> = HashMap::new();
    for req in &plan {
        by_frame.insert(normalize_hex_key(&req.frame_hex), req.key.clone());
    }
    let transcript = value["transcript"]
        .as_array()
        .ok_or_else(|| "Evidenz-JSON enthält keine transcript-Liste.".to_string())?;
    let mut replies: Replies = BTreeMap::new();
    for entry in transcript {
        let tx = entry["tx"].as_str().unwrap_or("");
        let Some(key) = by_frame.get(&normalize_hex_key(tx)) else {
            continue;
        };
        let list = replies.entry(key.clone()).or_default();
        if let Some(items) = entry["replies"].as_array() {
            for rep in items {
                let payload_hex = rep["payload"].as_str().unwrap_or("");
                if let Some(bytes) = hex_to_bytes(payload_hex) {
                    list.push(bytes);
                }
            }
        }
    }
    let captured_at = value["generated_at"].as_str().unwrap_or("").to_string();
    Ok((replies, captured_at))
}

pub fn decode_evidence(evidence_json: &str) -> Result<DeviceSnapshot, String> {
    let (replies, captured_at) = evidence_payloads(evidence_json)?;
    Ok(decode(&replies, "evidence", &captured_at))
}

/// Live-Eingabe: JSON-Objekt `{ "<key>": ["<payload hex>", ...], ... }`.
pub fn decode_payloads_json(payloads_json: &str, source: &str, captured_at: &str) -> Result<DeviceSnapshot, String> {
    let value: Value = serde_json::from_str(payloads_json)
        .map_err(|e| format!("Antwort-JSON konnte nicht gelesen werden: {e}"))?;
    let obj = value
        .as_object()
        .ok_or_else(|| "Antwort-JSON muss ein Objekt sein.".to_string())?;
    let mut replies: Replies = BTreeMap::new();
    for (key, payloads) in obj {
        let mut list = Vec::new();
        if let Some(arr) = payloads.as_array() {
            for item in arr {
                if let Some(text) = item.as_str() {
                    if let Some(bytes) = hex_to_bytes(text) {
                        list.push(bytes);
                    }
                }
            }
        }
        replies.insert(key.clone(), list);
    }
    Ok(decode(&replies, source, captured_at))
}

/// In die Bibliothek eingebettete Leseprobe vom 21.12.2026.
pub const SAMPLE_EVIDENCE_JSON: &str = include_str!("../../evidence/2026-12-21-readonly-ble.json");

pub fn sample_snapshot() -> DeviceSnapshot {
    let mut snap = decode_evidence(SAMPLE_EVIDENCE_JSON).expect("eingebettete Evidenz ist gültig");
    snap.source = "sample".to_string();
    snap
}

// ---------------------------------------------------------------------------
// Tests
// ---------------------------------------------------------------------------

#[cfg(test)]
mod tests {
    use super::*;

    fn snap() -> DeviceSnapshot {
        decode_evidence(SAMPLE_EVIDENCE_JSON).unwrap()
    }

    #[test]
    fn decodes_identity_and_status() {
        let s = snap();
        assert_eq!(s.source, "evidence");
        assert_eq!(s.captured_at, "2026-12-21T17:42:25.123448");
        assert_eq!(s.chip.as_deref(), Some("AB1565_Headset"));
        assert_eq!(s.chip_family.as_deref(), Some("AB1568"));
        assert_eq!(s.nvdm_version, Some(3));
        assert_eq!(s.model_prefix.as_deref(), Some("0ECB"));
        assert_eq!(s.model_name_field.as_deref(), Some("215D"));
        assert_eq!(s.firmware.as_deref(), Some("1.5.0"));
        assert_eq!(s.battery_percent, Some(60));
        assert_eq!(s.battery_role, Some(0));
        assert!(s.missing.is_empty(), "fehlende Schlüssel: {:?}", s.missing);
    }

    #[test]
    fn decodes_noise_and_settings() {
        let s = snap();
        let noise = s.noise.as_ref().unwrap();
        assert_eq!(noise.filter, 10);
        assert_eq!(noise.label, "talkThru");
        assert_eq!(noise.label_text, "TalkThru");
        assert_eq!(noise.anc_level, Some(0));
        assert_eq!(noise.aa_level, Some(0));
        assert_eq!(s.aa_level, Some(0));

        let a = s.auto_off.as_ref().unwrap();
        assert!(a.enabled);
        assert_eq!(a.seconds, 1800);
        assert_eq!(a.minutes, 30);
        assert!(a.consistent);

        let va = s.voice_aware.as_ref().unwrap();
        assert!(va.enabled);
        assert_eq!(va.level, 3);
        assert_eq!(va.level_label, "Hoch (3)");

        let p = s.prompts.as_ref().unwrap();
        assert!(p.spoken);
        assert_eq!(p.raw, 0);
        assert_eq!(p.label, "Sprachansagen");

        let asst = s.assistant.as_ref().unwrap();
        assert_eq!(asst.raw, 0xFF);
        assert_eq!(asst.code, "phone");
        assert_eq!(asst.label, "Telefon");

        let av = s.smart_av.as_ref().unwrap();
        assert_eq!(av.key, 0);
        assert_eq!((av.aac, av.sbc, av.latency1, av.latency2), (256, 53, 150, 250));
        assert_eq!(av.profile, "audio");
        assert!(av.matches_documented);

        let b = s.balance.as_ref().unwrap();
        assert!(b.on);
        assert_eq!(b.level, 100);
        assert!(b.centered);
        assert_eq!(b.label, "Mitte (100)");

        assert_eq!(s.safe_sound, Some(false));
    }

    #[test]
    fn decodes_equalizer_structure() {
        let s = snap();
        let eq = &s.eq;
        assert_eq!(eq.audio_path_key.as_deref(), Some("0xE401"));
        assert_eq!(eq.subset_key.as_deref(), Some("0xE402"));
        assert_eq!(eq.audio_path_entries.len(), 2);
        assert_eq!(eq.audio_path_entries[0], EqGroupEntry { kind: 0, key: "0xE402".into() });
        assert_eq!(eq.audio_path_entries[1], EqGroupEntry { kind: 1, key: "0xE403".into() });

        assert_eq!(eq.groups.len(), 3);
        assert_eq!(eq.groups[0].entries.len(), 2);
        assert_eq!(eq.groups[0].entries[0].key, "0xE410");
        assert_eq!(eq.groups[0].entries[1].key, "0xE42A");
        assert_eq!(eq.groups[0].record_key, "0xE410");
        assert_eq!(eq.groups[0].custom_slot, None);
        assert!(eq.groups[0].preset);
        assert_eq!(eq.groups[0].category, 1);

        assert_eq!(eq.groups[1].entries.len(), 1);
        assert_eq!(eq.groups[1].record_key, "0xE42B");
        assert_eq!(eq.groups[1].custom_slot, None);
        assert_eq!(eq.groups[1].category, 2);

        assert_eq!(eq.groups[2].entries.len(), 1);
        assert_eq!(eq.groups[2].record_key, "0xE42C");
        assert_eq!(eq.groups[2].custom_slot, Some(0));
        assert!(!eq.groups[2].preset);
        assert_eq!(eq.groups[2].category, 101);

        assert_eq!(eq.running_group, Some(3));
        assert_eq!(eq.running_custom_slot, Some(0));
    }

    #[test]
    fn decodes_equalizer_slots() {
        let s = snap();
        let slots = &s.eq.custom_slots;
        assert_eq!(slots.len(), 4);

        let s0 = &slots[0];
        assert!(s0.ui_present);
        assert_eq!(s0.rescale_flag, Some(0));
        assert_eq!(s0.bands.len(), 10);
        let freqs: Vec<f64> = s0.bands.iter().map(|b| b.frequency_hz).collect();
        assert_eq!(freqs, vec![32.0, 64.0, 125.0, 250.0, 500.0, 1000.0, 2000.0, 4000.0, 8000.0, 16000.0]);
        let gains: Vec<f64> = s0.bands.iter().map(|b| b.gain_db).collect();
        assert_eq!(gains, vec![4.0, 4.5, 4.5, 3.5, -1.0, 0.0, 0.0, 2.0, 2.0, 0.0]);
        assert!(s0.bands.iter().all(|b| b.enabled && b.band_type == 2 && b.q == 1.0));
        assert_eq!(s0.bands[0].bandwidth_hz, 32.0);
        assert_eq!(s0.bands[9].bandwidth_hz, 16000.0);
        let x0 = s0.extra.as_ref().unwrap();
        assert_eq!(x0.category, 10);
        assert_eq!(x0.payload_id, 9);
        assert_eq!(x0.sample_rate_hz, 44100);
        assert_eq!(x0.band_count, 10);
        assert_eq!(x0.master_gain_db, 0.0);
        assert_eq!(x0.category_kind, "preset");
        assert_eq!(x0.category_label, "Preset (Airoha-Kategorie 10)");
        assert_eq!(s0.peak_db, Some(7.46));
        assert_eq!(s0.group_index, Some(3));
        assert!(s0.listed_in_subset);
        assert!(s0.active);
        assert_eq!(s0.category_kind, "preset");

        for (i, slot) in slots.iter().enumerate().skip(1) {
            assert_eq!(slot.slot as usize, i);
            assert!(slot.ui_present);
            assert_eq!(slot.bands.len(), 10);
            assert!(slot.bands.iter().all(|b| !b.enabled && b.band_type == 2 && b.gain_db == 0.0 && b.q == 2.0));
            let x = slot.extra.as_ref().unwrap();
            assert_eq!(x.category, 101);
            assert_eq!(x.payload_id, 0);
            assert_eq!(x.sample_rate_hz, 44100);
            assert_eq!(x.band_count, 0);
            assert_eq!(x.master_gain_db, 0.0);
            assert_eq!(x.category_kind, "custom");
            assert_eq!(slot.peak_db, None);
            assert!(!slot.listed_in_subset);
            assert_eq!(slot.group_index, None);
            assert!(!slot.active);
        }
    }

    #[test]
    fn warnings_state_the_limits_honestly() {
        let s = snap();
        assert!(s.warnings.iter().any(|w| w.contains("Slots 1–3")));
        assert!(s.warnings.iter().any(|w| w.contains("nur gelesen")));
        assert!(s.warnings.iter().any(|w| w.contains("nicht getestet")));
        assert!(!s.warnings.iter().any(|w| w.contains("Nicht beantwortet")));
    }

    #[test]
    fn payload_json_roundtrip_matches_evidence_decode() {
        let (replies, _captured) = evidence_payloads(SAMPLE_EVIDENCE_JSON).unwrap();
        let mut map = serde_json::Map::new();
        for (key, list) in &replies {
            let arr: Vec<Value> = list
                .iter()
                .map(|p| Value::String(p.iter().map(|b| format!("{:02X}", b)).collect::<Vec<_>>().join(" ")))
                .collect();
            map.insert(key.clone(), Value::Array(arr));
        }
        let json = Value::Object(map).to_string();
        let live = decode_payloads_json(&json, "live", "2026-12-22T09:00:00Z").unwrap();
        let ev = decode_evidence(SAMPLE_EVIDENCE_JSON).unwrap();
        assert_eq!(live.source, "live");
        assert_eq!(live.chip, ev.chip);
        assert_eq!(live.noise, ev.noise);
        assert_eq!(live.auto_off, ev.auto_off);
        assert_eq!(live.smart_av, ev.smart_av);
        assert_eq!(live.eq, ev.eq);
        assert_eq!(live.warnings, ev.warnings);
        assert!(live.missing.is_empty());
    }

    #[test]
    fn missing_and_error_replies_are_reported() {
        let mut replies: Replies = BTreeMap::new();
        replies.insert("chip".to_string(), vec![vec![0x00]]); // Länge 0 → leerer Chip
        replies.insert("noise".to_string(), vec![vec![0x05, 0x00, 0x01, 0x0A, 0x00, 0x00]]); // Status 1 → Fehler
        replies.insert("balance".to_string(), vec![vec![0x00, 0x01, 0x64]]);
        let s = decode(&replies, "live", "t");
        assert_eq!(s.chip, None);
        assert_eq!(s.noise, None);
        assert_eq!(s.balance.as_ref().unwrap().level, 100);
        assert_eq!(s.missing.len(), 29);
        assert!(s.missing.contains(&"chip".to_string()));
        assert!(s.missing.contains(&"noise".to_string()));
        assert!(!s.missing.contains(&"balance".to_string()));
        assert!(s.warnings.iter().any(|w| w.contains("Nicht beantwortete Leseanfragen")));
    }

    #[test]
    fn unknown_modes_and_values_are_flagged() {
        let mut replies: Replies = BTreeMap::new();
        // noise: Filter 3 (unbekannt), ANC-Level 300
        replies.insert("noise".into(), vec![vec![0x05, 0x00, 0x00, 0x03, 0x2C, 0x01]]);
        // prompts: 7 (weder 0 noch 255)
        replies.insert("prompts".into(), vec![vec![0x00, 0x09, 0x00, 0x07]]);
        // balance: 50
        replies.insert("balance".into(), vec![vec![0x00, 0x01, 0x32]]);
        // autoOff: zwei unterschiedliche Records, 2700 s
        replies.insert(
            "autoOff".into(),
            vec![vec![0x00, 0x01, 0x00, 0x01, 0x00, 0x8C, 0x0A, 0x01, 0x00, 0x08, 0x07]],
        );
        // smartAv: unbekannte Werte
        let mut av = vec![0x00];
        av.extend_from_slice(&[0x01, 0x00, 0x02, 0x00, 0x03, 0x00, 0x04, 0x00, 0x00, 0x00, 0x05, 0x00, 0x00, 0x00]);
        replies.insert("smartAv".into(), vec![av]);
        let s = decode(&replies, "live", "t");
        let n = s.noise.as_ref().unwrap();
        assert_eq!(n.label, "unknown");
        assert_eq!(n.anc_level, Some(300));
        assert!(s.prompts.is_none());
        let a = s.auto_off.as_ref().unwrap();
        assert!(!a.consistent);
        assert_eq!(a.seconds, 2700);
        assert_eq!(a.minutes, 45);
        let b = s.balance.as_ref().unwrap();
        assert_eq!(b.level, 50);
        assert!(!b.centered);
        let av = s.smart_av.as_ref().unwrap();
        assert_eq!(av.profile, "custom");
        assert!(!av.matches_documented);
        assert!(s.warnings.iter().any(|w| w.contains("Filter 3")));
        assert!(s.warnings.iter().any(|w| w.contains("Sprachansagen")));
        assert!(s.warnings.iter().any(|w| w.contains("Auto-Off")));
        assert!(s.warnings.iter().any(|w| w.contains("Smart A/V")));
        assert!(s.warnings.iter().any(|w| w.contains("Balance-Stufe 50")));
    }

    #[test]
    fn chip_family_mapping() {
        assert_eq!(chip_family_of("AB1565_Headset"), "AB1568");
        assert_eq!(chip_family_of("AB1568_DUAL_CHIP"), "AB1568");
        assert_eq!(chip_family_of("AB1562E_Earbuds"), "AB1562");
        assert_eq!(chip_family_of("AB1577S_Earbuds"), "AB158X");
        assert_eq!(chip_family_of("AB1555_Earbuds"), "AB155X");
        assert_eq!(chip_family_of("MT2833"), "AB158X");
        assert_eq!(chip_family_of("MT2822"), "AB1568");
    }

    #[test]
    fn sample_snapshot_is_marked_as_sample() {
        let s = sample_snapshot();
        assert_eq!(s.source, "sample");
        assert_eq!(s.firmware.as_deref(), Some("1.5.0"));
        assert_eq!(s.eq.custom_slots[0].peak_db, Some(7.46));
    }
}
