//! C-Schnittstelle (JSON) für die SwiftUI-App.
//!
//! Alle Funktionen liefern einen JSON-Text zurück, der mit
//! `tunecore_free_string` freigegeben werden muss. Antworten haben die Form
//! `{"ok":true, ...}` oder `{"ok":false,"error":"..."}`.

use crate::decode::{self, DeviceSnapshot};
use crate::profile::{self, ProfileBundle, SoundProfile};
use crate::protocol;
use crate::write_plan;
use serde_json::{json, Value};
use std::ffi::{CStr, CString};
use std::os::raw::c_char;
use std::panic::{catch_unwind, AssertUnwindSafe};

fn c_out(text: String) -> *mut c_char {
    CString::new(text)
        .unwrap_or_else(|_| CString::new("{\"ok\":false,\"error\":\"Interner Fehler\"}").unwrap())
        .into_raw()
}

fn err(message: impl Into<String>) -> *mut c_char {
    c_out(json!({ "ok": false, "error": message.into() }).to_string())
}

fn ok(mut fields: serde_json::Map<String, Value>) -> *mut c_char {
    fields.insert("ok".to_string(), Value::Bool(true));
    c_out(Value::Object(fields).to_string())
}

fn ok_value(value: Value) -> *mut c_char {
    match value {
        Value::Object(fields) => ok(fields),
        other => {
            let mut fields = serde_json::Map::new();
            fields.insert("value".to_string(), other);
            ok(fields)
        }
    }
}

unsafe fn text_arg<'a>(ptr: *const c_char) -> Result<&'a str, String> {
    if ptr.is_null() {
        return Err("Fehlender Textparameter.".to_string());
    }
    CStr::from_ptr(ptr)
        .to_str()
        .map_err(|_| "Parameter ist kein gültiger UTF-8-Text.".to_string())
}

unsafe fn opt_text_arg<'a>(ptr: *const c_char) -> Result<Option<&'a str>, String> {
    if ptr.is_null() {
        Ok(None)
    } else {
        CStr::from_ptr(ptr)
            .to_str()
            .map(Some)
            .map_err(|_| "Parameter ist kein gültiger UTF-8-Text.".to_string())
    }
}

fn guard(f: impl FnOnce() -> Result<*mut c_char, String>) -> *mut c_char {
    match catch_unwind(AssertUnwindSafe(f)) {
        Ok(Ok(ptr)) => ptr,
        Ok(Err(message)) => err(message),
        Err(_) => err("Interner Fehler im Kern."),
    }
}

fn parse_profile(json: &str) -> Result<SoundProfile, String> {
    serde_json::from_str(json).map_err(|e| format!("Profil konnte nicht gelesen werden: {e}"))
}

fn parse_snapshot(json: &str) -> Result<DeviceSnapshot, String> {
    serde_json::from_str(json).map_err(|e| format!("Geräte-Snapshot konnte nicht gelesen werden: {e}"))
}

/// Version des Kerns als einfacher Text (kein JSON).
#[no_mangle]
pub extern "C" fn tunecore_version() -> *mut c_char {
    c_out(crate::CORE_VERSION.to_string())
}

/// Gibt einen von tunecore gelieferten String frei.
///
/// # Safety
/// `ptr` muss von einer tunecore-Funktion stammen und darf nur einmal freigegeben werden.
#[no_mangle]
pub unsafe extern "C" fn tunecore_free_string(ptr: *mut c_char) {
    if !ptr.is_null() {
        drop(CString::from_raw(ptr));
    }
}

#[no_mangle]
pub extern "C" fn tunecore_read_plan_json() -> *mut c_char {
    guard(|| {
        let requests = protocol::read_plan();
        Ok(ok_value(json!({ "requests": requests })))
    })
}

#[no_mangle]
pub extern "C" fn tunecore_sample_profiles_json() -> *mut c_char {
    guard(|| Ok(ok_value(json!({ "profiles": profile::sample_profiles() }))))
}

#[no_mangle]
pub extern "C" fn tunecore_sample_snapshot_json() -> *mut c_char {
    guard(|| Ok(ok_value(json!({ "snapshot": decode::sample_snapshot() }))))
}

/// # Safety
/// `profile_json` muss ein gültiger, nullterminierter UTF-8-String sein.
#[no_mangle]
pub unsafe extern "C" fn tunecore_normalize_profile_json(profile_json: *const c_char) -> *mut c_char {
    guard(|| {
        let raw = text_arg(profile_json)?;
        let input = parse_profile(raw)?;
        let (normalized, changes) = profile::normalize_profile(&input);
        Ok(ok_value(json!({ "profile": normalized, "changes": changes })))
    })
}

/// # Safety
/// `a_json` und `b_json` müssen gültige, nullterminierte UTF-8-Strings sein.
#[no_mangle]
pub unsafe extern "C" fn tunecore_compare_profiles_json(
    a_json: *const c_char,
    b_json: *const c_char,
) -> *mut c_char {
    guard(|| {
        let a = parse_profile(text_arg(a_json)?)?;
        let b = parse_profile(text_arg(b_json)?)?;
        let differences = profile::compare_profiles(&a, &b);
        Ok(ok_value(json!({ "differences": differences })))
    })
}

/// # Safety
/// Alle Zeiger müssen gültige, nullterminierte UTF-8-Strings sein oder null.
#[no_mangle]
pub unsafe extern "C" fn tunecore_export_bundle_json(
    profiles_json: *const c_char,
    active_id_or_null: *const c_char,
    snapshot_json_or_null: *const c_char,
    exported_at: *const c_char,
) -> *mut c_char {
    guard(|| {
        let profiles: Vec<SoundProfile> = serde_json::from_str(text_arg(profiles_json)?)
            .map_err(|e| format!("Profile konnten nicht gelesen werden: {e}"))?;
        let active = opt_text_arg(active_id_or_null)?;
        let snapshot = match opt_text_arg(snapshot_json_or_null)? {
            Some(text) if !text.trim().is_empty() => Some(parse_snapshot(text)?),
            _ => None,
        };
        let exported = text_arg(exported_at).unwrap_or("");
        let bundle: ProfileBundle = profile::export_bundle(&profiles, active, snapshot, exported);
        Ok(ok_value(json!({ "bundle": bundle })))
    })
}

/// # Safety
/// `bundle_json` muss ein gültiger, nullterminierter UTF-8-String sein.
#[no_mangle]
pub unsafe extern "C" fn tunecore_import_bundle_json(bundle_json: *const c_char) -> *mut c_char {
    guard(|| {
        let text = text_arg(bundle_json)?;
        let result = profile::import_bundle(text)?;
        let mut fields = serde_json::Map::new();
        fields.insert("profiles".into(), json!(result.profiles));
        fields.insert("activeProfileId".into(), json!(result.active_profile_id));
        fields.insert("warnings".into(), json!(result.warnings));
        Ok(ok(fields))
    })
}

/// # Safety
/// Alle Zeiger müssen gültige, nullterminierte UTF-8-Strings sein.
#[no_mangle]
pub unsafe extern "C" fn tunecore_decode_payloads_json(
    payloads_json: *const c_char,
    source: *const c_char,
    captured_at: *const c_char,
) -> *mut c_char {
    guard(|| {
        let payloads = text_arg(payloads_json)?;
        let source = text_arg(source).unwrap_or("live");
        let captured = text_arg(captured_at).unwrap_or("");
        let snapshot = decode::decode_payloads_json(payloads, source, captured)?;
        Ok(ok_value(json!({ "snapshot": snapshot })))
    })
}

/// # Safety
/// `evidence_json` muss ein gültiger, nullterminierter UTF-8-String sein.
#[no_mangle]
pub unsafe extern "C" fn tunecore_decode_evidence_json(evidence_json: *const c_char) -> *mut c_char {
    guard(|| {
        let text = text_arg(evidence_json)?;
        let snapshot = decode::decode_evidence(text)?;
        Ok(ok_value(json!({ "snapshot": snapshot })))
    })
}

/// # Safety
/// `profile_json` und `snapshot_json` müssen gültige, nullterminierte UTF-8-Strings sein.
#[no_mangle]
pub unsafe extern "C" fn tunecore_write_plan_json(
    profile_json: *const c_char,
    snapshot_json: *const c_char,
) -> *mut c_char {
    guard(|| {
        let profile = parse_profile(text_arg(profile_json)?)?;
        let snapshot = parse_snapshot(text_arg(snapshot_json)?)?;
        let plan = write_plan::build_write_plan(&profile, &snapshot);
        Ok(ok_value(json!({ "plan": plan })))
    })
}

#[cfg(test)]
mod tests {
    use super::*;

    fn take(ptr: *mut c_char) -> Value {
        let text = unsafe { CStr::from_ptr(ptr).to_str().unwrap().to_string() };
        unsafe { tunecore_free_string(ptr) };
        serde_json::from_str(&text).unwrap()
    }

    fn c(s: &str) -> CString {
        CString::new(s).unwrap()
    }

    #[test]
    fn version_is_plain_text() {
        let ptr = tunecore_version();
        let text = unsafe { CStr::from_ptr(ptr).to_str().unwrap().to_string() };
        unsafe { tunecore_free_string(ptr) };
        assert_eq!(text, crate::CORE_VERSION);
    }

    #[test]
    fn null_pointers_return_error_envelopes() {
        let v = take(unsafe { tunecore_normalize_profile_json(std::ptr::null()) });
        assert_eq!(v["ok"], false);
        assert!(v["error"].as_str().unwrap().contains("Fehlender Textparameter"));

        let v = take(unsafe {
            tunecore_compare_profiles_json(std::ptr::null(), std::ptr::null())
        });
        assert_eq!(v["ok"], false);

        let v = take(unsafe { tunecore_write_plan_json(std::ptr::null(), std::ptr::null()) });
        assert_eq!(v["ok"], false);
    }

    #[test]
    fn invalid_json_returns_german_error() {
        let bad = c("{ kein json");
        let v = take(unsafe { tunecore_normalize_profile_json(bad.as_ptr()) });
        assert_eq!(v["ok"], false);
        assert!(v["error"].as_str().unwrap().contains("Profil konnte nicht gelesen werden"));
    }

    #[test]
    fn full_flow_through_ffi() {
        let profiles = take(tunecore_sample_profiles_json());
        assert_eq!(profiles["ok"], true);
        assert_eq!(profiles["profiles"].as_array().unwrap().len(), 6);
        let neutral = c(&profiles["profiles"][1].to_string());

        let normalized = take(unsafe { tunecore_normalize_profile_json(neutral.as_ptr()) });
        assert_eq!(normalized["ok"], true);
        assert!(normalized["changes"].as_array().unwrap().is_empty());

        let plan = take(tunecore_read_plan_json());
        assert_eq!(plan["requests"].as_array().unwrap().len(), 30);

        let snapshot = take(tunecore_sample_snapshot_json());
        assert_eq!(snapshot["ok"], true);
        assert_eq!(snapshot["snapshot"]["firmware"], "1.5.0");
        let snap_text = c(&snapshot["snapshot"].to_string());

        let wp = take(unsafe { tunecore_write_plan_json(neutral.as_ptr(), snap_text.as_ptr()) });
        assert_eq!(wp["ok"], true);
        assert_eq!(wp["plan"]["allowed"], false);
        assert_eq!(wp["plan"]["reason"], "write_not_verified");
        assert!(!wp["plan"]["steps"].as_array().unwrap().is_empty());

        let same = c(&profiles["profiles"][0].to_string());
        let compare = take(unsafe { tunecore_compare_profiles_json(same.as_ptr(), neutral.as_ptr()) });
        assert_eq!(compare["ok"], true);
        assert!(!compare["differences"].as_array().unwrap().is_empty());

        let all = c(&profiles["profiles"].to_string());
        let active = c("builtin-bass");
        let exported_at = c("2026-12-22T10:00:00Z");
        let bundle = take(unsafe {
            tunecore_export_bundle_json(all.as_ptr(), active.as_ptr(), snap_text.as_ptr(), exported_at.as_ptr())
        });
        assert_eq!(bundle["ok"], true);
        assert_eq!(bundle["bundle"]["activeProfileId"], "builtin-bass");
        assert_eq!(bundle["bundle"]["deviceSnapshot"]["firmware"], "1.5.0");
        let bundle_text = c(&bundle["bundle"].to_string());
        let imported = take(unsafe { tunecore_import_bundle_json(bundle_text.as_ptr()) });
        assert_eq!(imported["ok"], true);
        assert_eq!(imported["profiles"].as_array().unwrap().len(), 6);
        assert!(imported["warnings"]
            .as_array()
            .unwrap()
            .iter()
            .any(|w| w.as_str().unwrap().contains("Geräte-Snapshot")));
    }

    #[test]
    fn decode_payloads_ffi_works() {
        let payloads = c(r#"{"chip":["0e 00 41 42 31 35 36 35 5f 48 65 61 64 73 65 74"],"balance":["00 01 64"]}"#);
        let source = c("live");
        let captured = c("2026-12-22T09:00:00Z");
        let v = take(unsafe { tunecore_decode_payloads_json(payloads.as_ptr(), source.as_ptr(), captured.as_ptr()) });
        assert_eq!(v["ok"], true);
        assert_eq!(v["snapshot"]["chip"], "AB1565_Headset");
        assert_eq!(v["snapshot"]["balance"]["level"], 100);
        assert_eq!(v["snapshot"]["source"], "live");
        assert_eq!(v["snapshot"]["missing"].as_array().unwrap().len(), 28);

        let evidence = c(decode::SAMPLE_EVIDENCE_JSON);
        let ev = take(unsafe { tunecore_decode_evidence_json(evidence.as_ptr()) });
        assert_eq!(ev["ok"], true);
        assert_eq!(ev["snapshot"]["eq"]["customSlots"][0]["peakDb"], 7.46);
    }
}
