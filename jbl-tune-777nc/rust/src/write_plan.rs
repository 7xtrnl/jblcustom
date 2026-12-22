//! Schreibplan-Vorschau mit fest sperrendem Gate.
//!
//! Es gibt in tunecore v0.1 keinen Schalter, der Schreiben freigibt. Der Plan
//! zeigt nur, welche Befehle ein späterer, einzeln freigegebener Gerätetest
//! senden würde – und welche Schritte nicht berechenbar sind.

use crate::decode::DeviceSnapshot;
use crate::profile::{
    assistant_label, balance_label, format_gain_db, noise_mode_label, on_off, smart_av_label,
    voice_aware_level_label, DeviceSettings, SoundProfile, BAND_COUNT,
};
use crate::protocol::frame_hex;
use serde::Serialize;

pub const WRITE_GATE_REASON: &str = "write_not_verified";

pub const EV_DOC_AB1568: &str = "pairfree_doku_ab1568_nicht_am_geraet_getestet";
pub const EV_DOC_MODELL: &str = "pairfree_doku_777nc_nicht_am_geraet_getestet";
pub const EV_NOT_IMPLEMENTED: &str = "nicht_implementiert";

#[derive(Serialize, Clone, Debug, PartialEq)]
#[serde(rename_all = "camelCase")]
pub struct SettingIntent {
    /// "noise" | "autoOff" | "voiceAware" | "prompts" | "assistant" | "balance" | "safeSound" | "smartAv" | "eq"
    pub field: String,
    pub label: String,
    pub current: String,
    pub target: String,
    pub differs: bool,
}

#[derive(Serialize, Clone, Debug, PartialEq)]
#[serde(rename_all = "camelCase")]
pub struct WriteStep {
    pub order: u32,
    pub group: String,
    pub label: String,
    /// RACE-Befehlskennung(en), z. B. "0E06".
    pub cmd_id: String,
    pub frame_hex: Option<String>,
    /// "geplant_nicht_gesendet" | "nicht_berechenbar"
    pub status: String,
    pub evidence: String,
    pub note: String,
}

#[derive(Serialize, Clone, Debug, PartialEq)]
#[serde(rename_all = "camelCase")]
pub struct WritePlan {
    pub allowed: bool,
    pub reason: String,
    pub title: String,
    pub message: String,
    pub intents: Vec<SettingIntent>,
    pub steps: Vec<WriteStep>,
}

fn eq_detailed_gains(gains: &[f64]) -> String {
    gains
        .iter()
        .map(|g| format!("{:+.1}", g).replace('-', "−"))
        .collect::<Vec<_>>()
        .join(" / ")
}

fn eq_differs(profile: &SoundProfile, snapshot: &DeviceSnapshot) -> bool {
    let Some(slot0) = snapshot.eq.custom_slots.first() else {
        return true;
    };
    if !slot0.ui_present || slot0.bands.len() != BAND_COUNT {
        return true;
    }
    for (i, band) in profile.eq.iter().enumerate().take(BAND_COUNT) {
        let ui = &slot0.bands[i];
        if band.enabled != ui.enabled {
            return true;
        }
        if (band.gain_db - ui.gain_db).abs() > 0.005 {
            return true;
        }
        if (band.q - ui.q).abs() > 0.005 {
            return true;
        }
    }
    match &slot0.extra {
        Some(extra) => (profile.master_gain_db - extra.master_gain_db).abs() > 0.005,
        None => true,
    }
}

fn intent(
    field: &str,
    label: &str,
    current: String,
    target: String,
    differs: bool,
) -> SettingIntent {
    SettingIntent {
        field: field.to_string(),
        label: label.to_string(),
        current,
        target,
        differs,
    }
}

fn build_intents(profile: &SoundProfile, snapshot: &DeviceSnapshot) -> Vec<SettingIntent> {
    let s: &DeviceSettings = &profile.settings;
    let mut out = Vec::new();

    let (cur, differs) = match &snapshot.noise {
        Some(n) => (n.label_text.clone(), n.label != s.noise_mode),
        None => ("Nicht gelesen".to_string(), true),
    };
    out.push(intent(
        "noise",
        "Geräuschmodus",
        cur,
        noise_mode_label(&s.noise_mode).to_string(),
        differs,
    ));

    let target_auto = format!("{}, {} min", on_off(s.auto_off_enabled), s.auto_off_minutes);
    let (cur, differs) = match &snapshot.auto_off {
        Some(a) => (
            format!("{}, {} min", on_off(a.enabled), a.minutes),
            a.enabled != s.auto_off_enabled || a.minutes != s.auto_off_minutes,
        ),
        None => ("Nicht gelesen".to_string(), true),
    };
    out.push(intent("autoOff", "Auto-Off", cur, target_auto, differs));

    let target_va = format!(
        "{}, Stufe {}",
        on_off(s.voice_aware_enabled),
        s.voice_aware_level
    );
    let (cur, differs) = match &snapshot.voice_aware {
        Some(v) => (
            format!("{}, Stufe {}", on_off(v.enabled), v.level),
            v.enabled != s.voice_aware_enabled || v.level != s.voice_aware_level,
        ),
        None => ("Nicht gelesen".to_string(), true),
    };
    out.push(intent("voiceAware", "VoiceAware", cur, target_va, differs));

    let prompts_text = |spoken: bool| if spoken { "Sprachansagen" } else { "Töne" }.to_string();
    let (cur, differs) = match &snapshot.prompts {
        Some(p) => (prompts_text(p.spoken), p.spoken != s.spoken_prompts),
        None => ("Nicht gelesen".to_string(), true),
    };
    out.push(intent(
        "prompts",
        "Sprachansagen",
        cur,
        prompts_text(s.spoken_prompts),
        differs,
    ));

    let (cur, differs) = match &snapshot.assistant {
        Some(a) => (
            a.label.clone(),
            a.code != s.assistant,
        ),
        None => ("Nicht gelesen".to_string(), true),
    };
    out.push(intent(
        "assistant",
        "Assistent",
        cur,
        assistant_label(&s.assistant).to_string(),
        differs,
    ));

    let (cur, differs) = match &snapshot.balance {
        Some(b) => (balance_label(b.level), b.level != s.balance_level),
        None => ("Nicht gelesen".to_string(), true),
    };
    out.push(intent(
        "balance",
        "Balance",
        cur,
        balance_label(s.balance_level),
        differs,
    ));

    let (cur, differs) = match snapshot.safe_sound {
        Some(v) => (on_off(v).to_string(), v != s.safe_sound),
        None => ("Nicht gelesen".to_string(), true),
    };
    out.push(intent(
        "safeSound",
        "SafeSound",
        cur,
        on_off(s.safe_sound).to_string(),
        differs,
    ));

    let (cur, differs) = match &snapshot.smart_av {
        Some(a) => (
            if a.matches_documented {
                format!("{} [{}, {}, {}, {}]", a.profile_label, a.aac, a.sbc, a.latency1, a.latency2)
            } else {
                format!("Abweichend [{}, {}, {}, {}]", a.aac, a.sbc, a.latency1, a.latency2)
            },
            a.profile != s.smart_av_mode,
        ),
        None => ("Nicht gelesen".to_string(), true),
    };
    let doc_vals = crate::decode::DOCUMENTED_SMART_AV
        .iter()
        .find(|(id, _, _)| *id == s.smart_av_mode)
        .map(|(_, _, v)| v)
        .unwrap_or(&[0, 0, 0, 0]);
    out.push(intent(
        "smartAv",
        "Smart Audio & Video",
        cur,
        format!(
            "{} [{}, {}, {}, {}]",
            smart_av_label(&s.smart_av_mode),
            doc_vals[0],
            doc_vals[1],
            doc_vals[2],
            doc_vals[3]
        ),
        differs,
    ));

    let eq_cur = match snapshot.eq.custom_slots.first() {
        Some(slot) if slot.ui_present && !slot.bands.is_empty() => {
            let gains: Vec<f64> = slot.bands.iter().map(|b| b.gain_db).collect();
            let master = slot.extra.as_ref().map(|e| e.master_gain_db).unwrap_or(0.0);
            format!(
                "Slot 0: {} dB, Master {}",
                eq_detailed_gains(&gains),
                format_gain_db(master)
            )
        }
        _ => "Nicht gelesen".to_string(),
    };
    let eq_target = {
        let gains: Vec<f64> = profile.eq.iter().map(|b| b.gain_db).collect();
        format!(
            "Slot 0: {} dB, Master {}",
            eq_detailed_gains(&gains),
            format_gain_db(profile.master_gain_db)
        )
    };
    out.push(intent("eq", "Equalizer (PEQ)", eq_cur, eq_target, eq_differs(profile, snapshot)));

    out
}

fn base_note() -> &'static str {
    "Nur Vorschau. Das Gate ist gesperrt (write_not_verified); der Rahmen wird nicht gesendet."
}

fn chip_supports_ab1568(snapshot: &DeviceSnapshot) -> bool {
    matches!(snapshot.chip_family.as_deref(), Some("AB1568") | Some("AB158X"))
}

fn plan_steps(profile: &SoundProfile, snapshot: &DeviceSnapshot, intents: &[SettingIntent]) -> Vec<WriteStep> {
    let mut steps: Vec<WriteStep> = Vec::new();
    let s = &profile.settings;
    let ab1568 = chip_supports_ab1568(snapshot);
    let unsupported_note = "Chip-Familie wurde nicht als AB1568/AB158X gelesen; das AB1568-Befehlsformat ist damit nicht sicher ableitbar.";

    let mut push = |group: &str, label: String, cmd: &str, frame: Option<String>, status: &str, evidence: &str, note: String| {
        let order = steps.len() as u32 + 1;
        steps.push(WriteStep {
            order,
            group: group.to_string(),
            label,
            cmd_id: cmd.to_string(),
            frame_hex: frame,
            status: status.to_string(),
            evidence: evidence.to_string(),
            note,
        });
    };

    let differs = |field: &str| intents.iter().any(|i| i.field == field && i.differs);

    if differs("noise") {
        let payload: Option<Vec<u8>> = match s.noise_mode.as_str() {
            "off" => Some(vec![0x00, 0x0B]),
            "anc" => Some(vec![0x00, 0x0A, 0x01, 0x00]),
            "ambientAware" => Some(vec![0x00, 0x0A, 0x09, 0x04]),
            "talkThru" => Some(vec![0x00, 0x0A, 0x0A, 0x04]),
            _ => None,
        };
        if ab1568 {
            if let Some(payload) = payload {
                push(
                    "noise",
                    format!("Geräuschmodus auf {} setzen", noise_mode_label(&s.noise_mode)),
                    "0E06",
                    Some(frame_hex(0x0E06, &payload)),
                    "geplant_nicht_gesendet",
                    EV_DOC_AB1568,
                    format!(
                        "AB1568-Format: 0E06 00 0A <Filter> <Modus> (ANC 01/00, Ambient Aware 09/04, TalkThru 0A/04) bzw. 0E06 00 0B für Aus. Kein ANC-Stärkeregler: 0E06 00 1E ist nur für andere Modelle dokumentiert und nicht Teil dieses Plans. {}",
                        base_note()
                    ),
                );
            }
        } else {
            push(
                "noise",
                "Geräuschmodus setzen".to_string(),
                "0E06",
                None,
                "nicht_berechenbar",
                EV_DOC_AB1568,
                format!("{unsupported_note} {}", base_note()),
            );
        }
    }

    if differs("autoOff") {
        let seconds = s.auto_off_minutes * 60;
        let payload = [
            0x01,
            0x00,
            if s.auto_off_enabled { 0x01 } else { 0x00 },
            0x00,
            (seconds & 0xFF) as u8,
            ((seconds >> 8) & 0xFF) as u8,
        ];
        if ab1568 {
            push(
                "autoOff",
                format!(
                    "Auto-Off auf {}, {} min setzen",
                    on_off(s.auto_off_enabled),
                    s.auto_off_minutes
                ),
                "2C82",
                Some(frame_hex(0x2C82, &payload)),
                "geplant_nicht_gesendet",
                EV_DOC_MODELL,
                format!(
                    "Config-Schreiben 2C82, Einstellung 1: on u16, Sekunden u16 ({} s). Dokumentierte Optionen 30/60/120 min. {}",
                    seconds,
                    base_note()
                ),
            );
        } else {
            push(
                "autoOff",
                "Auto-Off setzen".to_string(),
                "2C82",
                None,
                "nicht_berechenbar",
                EV_DOC_MODELL,
                format!("{unsupported_note} {}", base_note()),
            );
        }
    }

    if differs("voiceAware") {
        if ab1568 {
            push(
                "voiceAware",
                format!("VoiceAware {}", if s.voice_aware_enabled { "einschalten" } else { "ausschalten" }),
                "2C82",
                Some(frame_hex(0x2C82, &[0x07, 0x00, if s.voice_aware_enabled { 0x01 } else { 0x00 }])),
                "geplant_nicht_gesendet",
                EV_DOC_MODELL,
                format!("Config 7 (VoiceAware-Schalter): on u8. {}", base_note()),
            );
            push(
                "voiceAware",
                format!("VoiceAware-Stufe auf {} setzen", voice_aware_level_label(s.voice_aware_level)),
                "2C82",
                Some(frame_hex(0x2C82, &[0x06, 0x00, s.voice_aware_level, 0x00])),
                "geplant_nicht_gesendet",
                EV_DOC_MODELL,
                format!("Config 6 (VoiceAware-Stufe): Stufe u16 LE (1–3). {}", base_note()),
            );
        } else {
            push(
                "voiceAware",
                "VoiceAware setzen".to_string(),
                "2C82",
                None,
                "nicht_berechenbar",
                EV_DOC_MODELL,
                format!("{unsupported_note} {}", base_note()),
            );
        }
    }

    if differs("prompts") {
        let value: u8 = if s.spoken_prompts { 0x00 } else { 0xFF };
        if ab1568 {
            push(
                "prompts",
                format!("Sprachausgabe auf {}", if s.spoken_prompts { "Sprachansagen" } else { "Töne" }),
                "2C82",
                Some(frame_hex(0x2C82, &[0x09, 0x00, value])),
                "geplant_nicht_gesendet",
                EV_DOC_MODELL,
                format!(
                    "Config 9 (Sprachansagen): 00 = gesprochen, FF = Töne. Ein „Aus“ für Ansagen ist nicht dokumentiert. {}",
                    base_note()
                ),
            );
        } else {
            push(
                "prompts",
                "Sprachausgabe setzen".to_string(),
                "2C82",
                None,
                "nicht_berechenbar",
                EV_DOC_MODELL,
                format!("{unsupported_note} {}", base_note()),
            );
        }
    }

    if differs("assistant") {
        let byte: u8 = match s.assistant.as_str() {
            "phone" => 0xFF,
            "google" => 0x01,
            _ => 0xFF,
        };
        push(
            "assistant",
            format!("Assistent auf {} setzen (NV F2EA)", assistant_label(&s.assistant)),
            "0A01",
            Some(frame_hex(0x0A01, &[0xEA, 0xF2, byte])),
            "geplant_nicht_gesendet",
            EV_DOC_MODELL,
            format!(
                "NV-Schlüssel F2EA (Assistent) schreiben: FF = Telefon, 01 = Google Assistant. Kopfhörer-Fall ohne Relay zum zweiten Ohrhörer. {}",
                base_note()
            ),
        );
        push(
            "assistant",
            "NV F2EA neu laden".to_string(),
            "0A09",
            Some(frame_hex(0x0A09, &[0xEA, 0xF2])),
            "geplant_nicht_gesendet",
            EV_DOC_MODELL,
            format!("NV-Reload des Assistenten-Schlüssels direkt nach dem Schreiben (PairFree: JblAirohaAssistant). {}", base_note()),
        );
    }

    if differs("balance") {
        let on: u8 = if s.balance_level == crate::profile::BALANCE_CENTER { 0x00 } else { 0x01 };
        push(
            "balance",
            format!("Balance auf {} setzen", balance_label(s.balance_level)),
            "0036",
            Some(frame_hex(0x0036, &[on, s.balance_level])),
            "geplant_nicht_gesendet",
            EV_DOC_MODELL,
            format!("0036 <on> <Stufe 84–116>; 100 = Mitte = aus (on = 0). {}", base_note()),
        );
    }

    if differs("safeSound") {
        push(
            "safeSound",
            format!("SafeSound {}", if s.safe_sound { "einschalten" } else { "ausschalten" }),
            "0015",
            Some(frame_hex(0x0015, &[if s.safe_sound { 0x01 } else { 0x00 }])),
            "geplant_nicht_gesendet",
            EV_DOC_MODELL,
            format!("0015 <0|1>. Gegenstück zum Leseschlüssel 0014. {}", base_note()),
        );
    }

    if differs("smartAv") {
        let vals = crate::decode::DOCUMENTED_SMART_AV
            .iter()
            .find(|(id, _, _)| *id == s.smart_av_mode)
            .map(|(_, _, v)| *v);
        match vals {
            Some(v) => {
                let mut payload = vec![0xA8, 0x00];
                payload.extend_from_slice(&(v[0] as u16).to_le_bytes());
                payload.extend_from_slice(&(v[1] as u16).to_le_bytes());
                payload.extend_from_slice(&v[2].to_le_bytes());
                payload.extend_from_slice(&v[3].to_le_bytes());
                push(
                    "smartAv",
                    format!("Smart Audio & Video auf {} setzen", smart_av_label(&s.smart_av_mode)),
                    "1101",
                    Some(frame_hex(0x1101, &payload)),
                    "geplant_nicht_gesendet",
                    EV_DOC_MODELL,
                    format!(
                        "1101 A8 00 + Wert 1 (u16), Wert 2 (u16), Latenz 1 (u32), Latenz 2 (u32); Werte laut Gerätedatei [{}]. Andere Schlüssel als A8 sind nicht erlaubt. {}",
                        format!("{}, {}, {}, {}", v[0], v[1], v[2], v[3]),
                        base_note()
                    ),
                );
            }
            None => push(
                "smartAv",
                "Smart Audio & Video setzen".to_string(),
                "1101",
                None,
                "nicht_berechenbar",
                EV_DOC_MODELL,
                format!("Für den Modus \"{}\" sind keine dokumentierten Werte hinterlegt. {}", s.smart_av_mode, base_note()),
            ),
        }
    }

    if differs("eq") {
        push(
            "eq",
            "EQ-Kette (PEQ) für Custom-Slot 0 schreiben".to_string(),
            "0E2B/0E03/0A01/09FD/0900",
            None,
            "nicht_berechenbar",
            EV_NOT_IMPLEMENTED,
            format!(
                "Die PEQ-Koeffizienten liefert Airohas native PEQ-Bibliothek; dieser Teil ist in tunecore v0.1 nicht nachgebaut (kein GPL-Code übernommen). Die Kette wäre: 0E2B Sync (UI-Daten + Peak), 0E03 Echtzeit-Koeffizienten, 0A01 EF00/EF10/EF20/EF2C, 09FD Save, 0900 Gruppe wählen, Readback. {}",
                base_note()
            ),
        );
    }

    steps
}

/// Erzeugt die Schreibplan-Vorschau. `allowed` ist immer `false`.
pub fn build_write_plan(profile: &SoundProfile, snapshot: &DeviceSnapshot) -> WritePlan {
    let (normalized, _) = crate::profile::normalize_profile(profile);
    let intents = build_intents(&normalized, snapshot);
    let steps = plan_steps(&normalized, snapshot, &intents);
    let any_diff = intents.iter().any(|i| i.differs);
    let message = if any_diff {
        "Schreibzugriffe sind gesperrt: Am JBL Tune 777NC (Firmware 1.5.0) wurde noch kein Schreibbefehl getestet. Der Plan zeigt nur, was ein späterer, einzeln freigegebener Gerätetest senden würde. Es wird nichts gesendet."
    } else {
        "Das Profil entspricht dem gelesenen Gerätestand; es gäbe nichts zu schreiben. Schreiben bleibt gesperrt."
    };
    WritePlan {
        allowed: false,
        reason: WRITE_GATE_REASON.to_string(),
        title: "Vorschau: Profil auf Gerät anwenden (gesperrt)".to_string(),
        message: message.to_string(),
        intents,
        steps,
    }
}

// ---------------------------------------------------------------------------
// Tests
// ---------------------------------------------------------------------------

#[cfg(test)]
mod tests {
    use super::*;
    use crate::decode::sample_snapshot;
    use crate::profile::sample_profiles;

    fn profile(id: &str) -> SoundProfile {
        sample_profiles().into_iter().find(|p| p.id == id).unwrap()
    }

    #[test]
    fn gate_is_always_locked() {
        let snap = sample_snapshot();
        for p in sample_profiles() {
            let plan = build_write_plan(&p, &snap);
            assert!(!plan.allowed, "Gate darf nie offen sein ({})", p.id);
            assert_eq!(plan.reason, "write_not_verified");
            for step in &plan.steps {
                assert_ne!(step.status, "gesendet");
            }
        }
    }

    #[test]
    fn read_state_profile_matches_device_without_steps() {
        let snap = sample_snapshot();
        let plan = build_write_plan(&profile("builtin-device-read"), &snap);
        let differing: Vec<&SettingIntent> = plan.intents.iter().filter(|i| i.differs).collect();
        assert!(differing.is_empty(), "unerwartete Unterschiede: {:?}", differing);
        assert!(plan.steps.is_empty(), "unerwartete Schritte: {:?}", plan.steps);
        assert!(plan.message.contains("nichts zu schreiben"));
        assert!(!plan.allowed);
        // Der EQ-Vergleich nutzt die echten gelesenen Werte.
        let eq_intent = plan.intents.iter().find(|i| i.field == "eq").unwrap();
        assert!(eq_intent.current.contains("+4.0"));
        assert!(eq_intent.current.contains("+4.5"));
        assert!(eq_intent.current.contains("−1.0"));
        assert!(eq_intent.current.contains("+2.0"));
        assert!(eq_intent.current.contains("Master +0.0 dB"));
    }

    #[test]
    fn neutral_profile_plans_documented_frames_without_band_level() {
        let snap = sample_snapshot();
        let plan = build_write_plan(&profile("builtin-neutral"), &snap);
        assert!(!plan.allowed);

        let noise = plan.steps.iter().find(|s| s.group == "noise").unwrap();
        assert_eq!(noise.cmd_id, "0E06");
        assert_eq!(noise.frame_hex.as_deref(), Some("05 5A 06 00 06 0E 00 0A 01 00"));
        assert_eq!(noise.evidence, EV_DOC_AB1568);
        assert_eq!(noise.status, "geplant_nicht_gesendet");
        // Kein ANC-Stärkeregler (0x1E) im Plan.
        assert!(!plan.steps.iter().any(|s| s.cmd_id == "0E06" && s.frame_hex.as_deref().map(|f| f.contains("1E")).unwrap_or(false)));

        let auto = plan.steps.iter().find(|s| s.group == "autoOff").unwrap();
        assert_eq!(auto.cmd_id, "2C82");
        // on=1, 60 min = 3600 s = 0x0E10 → 01 00 01 00 10 0E
        assert_eq!(auto.frame_hex.as_deref(), Some("05 5A 08 00 82 2C 01 00 01 00 10 0E"));

        // Sprachansagen sind am Gerät schon gesprochen → kein Schritt.
        assert!(!plan.steps.iter().any(|s| s.group == "prompts"));

        // VoiceAware: Gerät an (Stufe 3), Profil aus (Stufe 2) → Schalter aus, Stufe 2
        let va: Vec<&WriteStep> = plan.steps.iter().filter(|s| s.group == "voiceAware").collect();
        assert_eq!(va.len(), 2);
        assert_eq!(va[0].frame_hex.as_deref(), Some("05 5A 05 00 82 2C 07 00 00"));
        assert_eq!(va[1].frame_hex.as_deref(), Some("05 5A 06 00 82 2C 06 00 02 00"));

        // Assistent bleibt Telefon → kein Schritt.
        assert!(!plan.steps.iter().any(|s| s.group == "assistant"));

        // Balance bleibt Mitte → kein Schritt.
        assert!(!plan.steps.iter().any(|s| s.group == "balance"));

        // SafeSound bleibt aus → kein Schritt.
        assert!(!plan.steps.iter().any(|s| s.group == "safeSound"));

        // Smart A/V: Audio → Normal [256, 46, 150, 250]
        let av = plan.steps.iter().find(|s| s.group == "smartAv").unwrap();
        assert_eq!(av.cmd_id, "1101");
        assert_eq!(
            av.frame_hex.as_deref(),
            Some("05 5A 10 00 01 11 A8 00 00 01 2E 00 96 00 00 00 FA 00 00 00")
        );

        // EQ bleibt unberechenbar und gesperrt.
        let eq = plan.steps.iter().find(|s| s.group == "eq").unwrap();
        assert_eq!(eq.status, "nicht_berechenbar");
        assert_eq!(eq.evidence, EV_NOT_IMPLEMENTED);
        assert!(eq.frame_hex.is_none());
    }

    #[test]
    fn quiet_safe_profile_plans_off_ambient_balance_and_assistant() {
        let snap = sample_snapshot();
        let mut p = profile("builtin-quiet-safe");
        p.settings.balance_level = 116;
        p.settings.assistant = "google".to_string();
        let plan = build_write_plan(&p, &snap);

        let noise = plan.steps.iter().find(|s| s.group == "noise").unwrap();
        assert_eq!(noise.frame_hex.as_deref(), Some("05 5A 06 00 06 0E 00 0A 09 04"));

        let safe = plan.steps.iter().find(|s| s.group == "safeSound").unwrap();
        assert_eq!(safe.frame_hex.as_deref(), Some("05 5A 03 00 15 00 01"));

        let bal = plan.steps.iter().find(|s| s.group == "balance").unwrap();
        assert_eq!(bal.frame_hex.as_deref(), Some("05 5A 04 00 36 00 01 74"));

        let asst: Vec<&WriteStep> = plan.steps.iter().filter(|s| s.group == "assistant").collect();
        assert_eq!(asst.len(), 2);
        assert_eq!(asst[0].frame_hex.as_deref(), Some("05 5A 05 00 01 0A EA F2 01"));
        assert_eq!(asst[1].frame_hex.as_deref(), Some("05 5A 04 00 09 0A EA F2"));

        let auto = plan.steps.iter().find(|s| s.group == "autoOff").unwrap();
        // 120 min = 7200 s = 0x1C20
        assert_eq!(auto.frame_hex.as_deref(), Some("05 5A 08 00 82 2C 01 00 01 00 20 1C"));
    }

    #[test]
    fn noise_off_and_balance_center_frames() {
        let snap = sample_snapshot();
        let mut p = profile("builtin-neutral");
        p.settings.noise_mode = "off".to_string();
        let plan = build_write_plan(&p, &snap);
        let noise = plan.steps.iter().find(|s| s.group == "noise").unwrap();
        assert_eq!(noise.frame_hex.as_deref(), Some("05 5A 04 00 06 0E 00 0B"));

        // Gerät gelesen mit Stufe 110; Profil will Mitte (100) → on = 0.
        let mut snap = sample_snapshot();
        snap.balance.as_mut().unwrap().level = 110;
        let p = profile("builtin-neutral");
        let plan = build_write_plan(&p, &snap);
        let bal = plan.steps.iter().find(|s| s.group == "balance").unwrap();
        assert_eq!(bal.frame_hex.as_deref(), Some("05 5A 04 00 36 00 00 64"));
    }

    #[test]
    fn unknown_chip_family_blocks_frame_generation() {
        let mut snap = sample_snapshot();
        snap.chip_family = None;
        snap.chip = None;
        let plan = build_write_plan(&profile("builtin-neutral"), &snap);
        assert!(!plan.allowed);
        for group in ["noise", "autoOff", "voiceAware"] {
            let step = plan.steps.iter().find(|s| s.group == group).unwrap();
            assert_eq!(step.status, "nicht_berechenbar", "Gruppe {group}");
            assert!(step.frame_hex.is_none(), "Gruppe {group}");
        }
        // Smart A/V nutzt den Schlüssel-Ereignis-Befehl 1101 und hängt nicht von der Chip-Familie ab.
        let av = plan.steps.iter().find(|s| s.group == "smartAv").unwrap();
        assert_eq!(av.status, "geplant_nicht_gesendet");
        // Die EQ-Kette bleibt nicht berechenbar; erlaubt ist nie etwas.
        let eq = plan.steps.iter().find(|s| s.group == "eq").unwrap();
        assert_eq!(eq.status, "nicht_berechenbar");
        assert!(!plan.allowed);
    }

    #[test]
    fn eq_change_only_plans_the_uncomputable_chain() {
        let snap = sample_snapshot();
        let mut p = profile("builtin-device-read");
        p.eq[0].gain_db = 5.0;
        let plan = build_write_plan(&p, &snap);
        let differing: Vec<&str> = plan.intents.iter().filter(|i| i.differs).map(|i| i.field.as_str()).collect();
        assert_eq!(differing, vec!["eq"]);
        assert_eq!(plan.steps.len(), 1);
        assert_eq!(plan.steps[0].group, "eq");
        assert_eq!(plan.steps[0].status, "nicht_berechenbar");
        assert!(!plan.allowed);
        // Master-Gain-Änderung wird ebenfalls erkannt.
        let mut p = profile("builtin-device-read");
        p.master_gain_db = -1.5;
        let plan = build_write_plan(&p, &snap);
        assert_eq!(plan.intents.iter().filter(|i| i.differs).count(), 1);
        assert!(plan.intents.iter().any(|i| i.field == "eq" && i.differs));
    }
}
