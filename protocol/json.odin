package mcp_protocol

import "core:encoding/json"
import "core:strings"
import "core:unicode/utf8"

VERSION :: "2026-07-28"
VERSION_KEY :: "io.modelcontextprotocol/protocolVersion"
CAPABILITIES :: "io.modelcontextprotocol/clientCapabilities"
CLIENT_INFO :: "io.modelcontextprotocol/clientInfo"
SERVER_INFO :: "io.modelcontextprotocol/serverInfo"

parse :: proc(data: string) -> (json.Value, bool) {
	if !utf8.valid_string(data) || strings.contains(data, "\x00") do return nil, false
	v, err := json.parse(data, .JSON, true)
	return v, err == .None
}

encode :: proc(v: json.Value) -> string {
	s, err := json.unparse(v, {spec = .JSON})
	if err != nil do return ""
	return s
}

object :: proc(v: json.Value) -> json.Object {
	o, _ := v.(json.Object)
	return o
}

array :: proc(v: json.Value) -> json.Array {
	a, _ := v.(json.Array)
	return a
}

str :: proc(v: json.Value) -> string {
	s, _ := v.(string)
	return s
}

number :: proc(v: json.Value) -> f64 {
	if i, ok := v.(i64); ok do return f64(i)
	n, _ := v.(f64)
	return n
}

@(private)
is_integer :: proc(v: json.Value) -> bool {
	_, ok := v.(i64)
	return ok
}

@(private)
is_float :: proc(v: json.Value) -> bool {
	_, ok := v.(f64)
	return ok
}

@(private)
is_string :: proc(v: json.Value) -> bool {
	_, ok := v.(string)
	return ok
}

@(private)
is_object :: proc(v: json.Value) -> bool {
	_, ok := v.(json.Object)
	return ok
}

@(private)
is_array :: proc(v: json.Value) -> bool {
	_, ok := v.(json.Array)
	return ok
}

@(private)
is_boolean :: proc(v: json.Value) -> bool {
	_, ok := v.(bool)
	return ok
}

@(private)
is_null :: proc(v: json.Value) -> bool {
	_, ok := v.(json.Null)
	return ok
}
