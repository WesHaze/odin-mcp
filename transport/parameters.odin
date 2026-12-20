package transport

import "core:encoding/json"
import "core:fmt"
import "core:strings"
import p "../protocol"
import "../server"

// Keys are complete, lower-case Mcp-Param header names.
Parameters :: map[string]string

@(private)
token :: proc(name: string) -> bool {
	if name == "" do return false
	for ch in name {
		if 'a' <= ch && ch <= 'z' || 'A' <= ch && ch <= 'Z' || '0' <= ch && ch <= '9' do continue
		if !strings.contains_rune("!#$%&'*+-.^_`|~", ch) do return false
	}
	return true
}

@(private)
collect :: proc(node, value: json.Value, reachable, property: bool, seen: ^map[string]bool, out: ^Parameters) -> bool {
	schema := p.object(node)
	if "x-mcp-header" in schema {
		if !reachable || !property do return false
		name := p.str(schema["x-mcp-header"])
		if !token(name) do return false
		key := fmt.aprintf("mcp-param-%s", strings.to_lower(name))
		if key in seen^ do return false
		seen^[key] = true
		_, null := value.(json.Null)
		present := value != nil && !null
		switch p.str(schema["type"]) {
		case "integer":
			if present {
				i, ok := value.(i64)
				if !ok || i < -9007199254740991 || i > 9007199254740991 do return false
				out^[key] = p.encode(value)
			}
		case "boolean":
			if present {
				if _, ok := value.(bool); !ok do return false
				out^[key] = p.encode(value)
			}
		case "string":
			if present {
				if _, ok := value.(string); !ok do return false
				out^[key] = header_value(p.str(value))
			}
		case: return false
		}
	}
	for k, child in schema {
		if k == "properties" {
			for field, sub in p.object(child) {
				if !collect(sub, p.object(value)[field], reachable, true, seen, out) do return false
			}
		} else if !collect(child, nil, false, false, seen, out) do return false
	}
	for child in p.array(node) {
		if !collect(child, nil, false, false, seen, out) do return false
	}
	return true
}

parameters :: proc(schema, arguments: json.Object) -> (Parameters, bool) {
	seen := make(map[string]bool)
	defer delete(seen)
	out := make(Parameters)
	ok := collect(schema, arguments, true, false, &seen, &out)
	return out, ok
}

@(private)
match_parameters :: proc(s: ^server.Server, msg: json.Object, supplied: Parameters) -> bool {
	if p.str(msg["method"]) != "tools/call" do return len(supplied) == 0
	params := p.object(msg["params"])
	for tool in s.tools {
		if p.str(tool.description["name"]) != p.str(params["name"]) do continue
		expected, ok := parameters(p.object(tool.description["inputSchema"]), p.object(params["arguments"]))
		if !ok || len(expected) != len(supplied) do return false
		for k, v in expected {
			if k not_in supplied || !matches_header(v, supplied[k]) do return false
		}
		return true
	}
	return len(supplied) == 0
}
