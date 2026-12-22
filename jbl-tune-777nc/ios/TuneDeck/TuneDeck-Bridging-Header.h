#ifndef TUNEDECK_BRIDGING_HEADER_H
#define TUNEDECK_BRIDGING_HEADER_H

// C-Schnittstelle des Rust-Kerns `tunecore` (siehe rust/src/ffi.rs).
// Alle Funktionen, die einen String zurückgeben, liefern JSON ({ok, ...})
// bzw. bei tunecore_version einfachen Text. Der Rückgabewert muss mit
// tunecore_free_string freigegeben werden.

char *tunecore_version(void);
char *tunecore_read_plan_json(void);
char *tunecore_sample_profiles_json(void);
char *tunecore_sample_snapshot_json(void);
char *tunecore_normalize_profile_json(const char *profile_json);
char *tunecore_compare_profiles_json(const char *a_json, const char *b_json);
char *tunecore_export_bundle_json(const char *profiles_json,
                                  const char *active_id_or_null,
                                  const char *snapshot_json_or_null,
                                  const char *exported_at);
char *tunecore_import_bundle_json(const char *bundle_json);
char *tunecore_decode_payloads_json(const char *payloads_json,
                                    const char *source,
                                    const char *captured_at);
char *tunecore_decode_evidence_json(const char *evidence_json);
char *tunecore_write_plan_json(const char *profile_json, const char *snapshot_json);
void tunecore_free_string(char *ptr);

#endif /* TUNEDECK_BRIDGING_HEADER_H */
