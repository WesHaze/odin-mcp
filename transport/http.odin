package transport

import "core:encoding/base64"
import "core:encoding/json"
import "core:fmt"
import "core:strings"
import p "../protocol"
import "../server"

// Map the named headers after rejecting duplicates at the HTTP boundary.
Headers :: struct {
	version, method, name: string,
}

header_value :: proc(value: string) -> string {
	escape := strings.trim(value, " \t") != value ||
	          strings.has_prefix(value, "=?base64?") && strings.has_suffix(value, "?=")
	for b in transmute([]byte)value {
		if (b < 32 && b != 9) || b > 126 do escape = true
	}
	if !escape do return value
	return fmt.aprintf("=?base64?%s?=", base64.encode(transmute([]byte)value))
}

headers :: proc(msg: json.Object) -> Headers {
	params := p.object(msg["params"])
	method := p.str(msg["method"])
	name: string
	switch method {
	case "tools/call", "prompts/get": name = p.str(params["name"])
	case "resources/read": name = p.str(params["uri"])
	}
	version := p.str(p.object(params["_meta"])[p.VERSION_KEY])
	return {version, method, header_value(name)}
}

@(private)
matches_header :: proc(expected, actual: string) -> bool {
	if expected == actual do return true
	if !strings.has_prefix(actual, "=?base64?") || !strings.has_suffix(actual, "?=") || len(actual) < 11 do return false
	data, err := base64.decode(actual[9:len(actual)-2])
	if err != nil do return false
	return header_value(string(data)) == expected
}

// Call only after host authentication, authorization and media-type checks.
// A missing Origin is represented by nil. Never accept an empty or null origin.
post :: proc(s: ^server.Server, h: Headers, data: string, origin: ^string, allowed: []string, supplied: Parameters = nil) -> (status: int, body: string) {
	if origin != nil {
		found := false
		for trusted in allowed {
			if origin^ == trusted && trusted != "" && trusted != "null" do found = true
		}
		if !found do return 403, ""
	}
	value, ok := p.parse(data)
	if !ok do return 400, p.encode(p.failure(nil, -32700, "Parse error"))
	msg := p.object(value)
	expected := headers(msg)
	if h.version == "" || h.method == "" || h.version != expected.version || h.method != expected.method ||
	   !matches_header(expected.name, h.name) || !match_parameters(s, msg, supplied) {
		return 400, p.encode(p.failure(msg["id"], -32020, "Header mismatch"))
	}
	// A subscription callback may finish the transaction synchronously.
	// Snapshot every value needed from request storage before calling it.
	listening := h.method == "subscriptions/listen" && "id" in msg
	reply := server.dispatch(s, value)
	if reply == nil {
		if listening do return 200, ""
		return 202, ""
	}
	code := p.number(p.object(reply["error"])["code"])
	switch code {
	case -32601: return 404, p.encode(reply)
	case -32600, -32602, -32020, -32021, -32022: return 400, p.encode(reply)
	}
	return 200, p.encode(reply)
}

event :: proc(msg: json.Object) -> string {
	return fmt.aprintf("data: %s\n\n", p.encode(msg))
}

// Pass a single complete SSE event. Comment-only events return nil, true.
read_event :: proc(frame: string) -> (msg: json.Object, ok: bool) {
	lines: [dynamic]string
	defer delete(lines)
	for line in strings.split_lines(frame) {
		if line == "data" do append(&lines, "")
		if strings.has_prefix(line, "data:") {
			data := line[5:]
			if strings.has_prefix(data, " ") do data = data[1:]
			append(&lines, data)
		}
	}
	if len(lines) == 0 do return nil, true
	v, parsed := p.parse(strings.join(lines[:], "\n"))
	if !parsed || !(p.valid("ServerNotification", v) || p.valid("JSONRPCResponse", v)) do return nil, false
	return p.object(v), true
}
