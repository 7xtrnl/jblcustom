//! tunecore – lokaler Kern von TuneDeck.
//!
//! Enthält bewusst keine Bluetooth- oder Netzwerkzugriffe:
//! * `profile`     – Profilmodell, Normalisierung, Beispielprofile, Vergleich, Bundle-Export/Import
//! * `protocol`    – RACE-Framing/Parser und der feste Leseplan (30 dokumentierte Leseanfragen)
//! * `decode`      – Decoder für Geräte-Snapshots (Evidenz-JSON oder Live-Antworten)
//! * `write_plan`  – Schreibplan-Vorschau; Schreiben ist über das Gate dauerhaft gesperrt
//! * `ffi`         – C-Schnittstelle (JSON) für die SwiftUI-App

pub mod decode;
pub mod ffi;
pub mod profile;
pub mod protocol;
pub mod write_plan;

pub const CORE_VERSION: &str = env!("CARGO_PKG_VERSION");
