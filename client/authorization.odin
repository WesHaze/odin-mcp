#+feature dynamic-literals
// Pure helpers for use with a host OAuth implementation. No network I/O.
package client

import "core:encoding/json"
import "core:fmt"
import p "../protocol"

// Inputs are trusted URL components after host validation. Path includes its leading slash.
resource_metadata :: proc(origin, path, challenge_url: string) -> [dynamic]string {
	if challenge_url != "" do return [dynamic]string{challenge_url}
	base := fmt.aprintf("%s/.well-known/oauth-protected-resource", origin)
	if path == "" || path == "/" do return [dynamic]string{base}
	return [dynamic]string{fmt.aprintf("%s%s", base, path), base}
}

issuer_metadata :: proc(origin, path: string) -> [dynamic]string {
	oauth := fmt.aprintf("%s/.well-known/oauth-authorization-server", origin)
	oidc := fmt.aprintf("%s/.well-known/openid-configuration", origin)
	if path == "" || path == "/" do return [dynamic]string{oauth, oidc}
	return [dynamic]string{
		fmt.aprintf("%s%s", oauth, path),
		fmt.aprintf("%s%s", oidc, path),
		fmt.aprintf("%s%s/.well-known/openid-configuration", origin, path),
	}
}

supports_s256 :: proc(expected_issuer: string, metadata: json.Object) -> bool {
	if expected_issuer == "" || p.str(metadata["issuer"]) != expected_issuer do return false
	for method in p.array(metadata["code_challenge_methods_supported"]) {
		if p.str(method) == "S256" do return true
	}
	return false
}

// Supply a decoded, unique iss parameter. The host checks state and PKCE separately.
issuer_matches :: proc(expected: string, received: ^string, required: bool) -> bool {
	if expected == "" do return false
	if received == nil do return !required
	return received^ == expected
}

Registration :: enum {Manual, Pre_Registered, Metadata_Document, Dynamic}

registration :: proc(known_client: bool, metadata: json.Object, has_document: bool) -> Registration {
	if known_client do return .Pre_Registered
	supported, _ := metadata["client_id_metadata_document_supported"].(bool)
	if supported && has_document do return .Metadata_Document
	if p.str(metadata["registration_endpoint"]) != "" do return .Dynamic
	return .Manual
}
