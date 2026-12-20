#+feature dynamic-literals
package server

import "core:encoding/json"
import p "../protocol"

Handler :: #type proc(params: json.Object, user: rawptr) -> (result: json.Object, err: Error)
Error :: struct {
	code:    i64,
	message: string,
	data:    json.Value,
}

Entry :: struct {
	description: json.Object,
	handle:      Handler,
}

Server :: struct {
	name, version: string,
	tools, resources, prompts: []Entry,
	templates: []json.Object,
	read_template, complete: Handler,
	listen: proc(id: json.Value, filter: json.Object, user: rawptr) -> Error,
	cancel: proc(params: json.Object, user: rawptr),
	user: rawptr,
}

text :: proc(value: string, failed := false) -> json.Object {
	block := json.Object{"type" = "text", "text" = value}
	return json.Object{"content" = json.Array{block}, "isError" = failed}
}

@(private)
discover :: proc(s: ^Server) -> json.Object {
	caps := json.Object{}
	if len(s.tools) > 0 do caps["tools"] = json.Object{}
	if len(s.resources)+len(s.templates) > 0 do caps["resources"] = json.Object{}
	if len(s.prompts) > 0 do caps["prompts"] = json.Object{}
	if s.listen != nil {
		if len(s.tools) > 0 do caps["tools"] = json.Object{"listChanged" = true}
		if len(s.prompts) > 0 do caps["prompts"] = json.Object{"listChanged" = true}
		if "resources" in caps do caps["resources"] = json.Object{"listChanged" = true, "subscribe" = true}
	}
	if s.complete != nil do caps["completions"] = json.Object{}
	return json.Object{"supportedVersions" = json.Array{p.VERSION}, "capabilities" = caps}
}

@(private)
catalog :: proc(entries: []Entry, field: string) -> json.Object {
	items := json.Array{}
	for e in entries do append(&items, e.description)
	return json.Object{field = items}
}

@(private)
invoke :: proc(s: ^Server, method: string, params: json.Object) -> (json.Object, Error) {
	entries: []Entry
	key := "name"
	handler: Handler
	switch method {
	case "server/discover": return discover(s), {}
	case "tools/list": return catalog(s.tools, "tools"), {}
	case "prompts/list": return catalog(s.prompts, "prompts"), {}
	case "resources/list": return catalog(s.resources, "resources"), {}
	case "resources/templates/list":
		items := json.Array{}
		for item in s.templates do append(&items, item)
		return json.Object{"resourceTemplates" = items}, {}
	case "tools/call": entries = s.tools
	case "prompts/get": entries = s.prompts
	case "resources/read":
		entries, key, handler = s.resources, "uri", s.read_template
	case "completion/complete": handler = s.complete
	}
	for entry in entries {
		if p.str(entry.description[key]) == p.str(params[key]) {
			handler = entry.handle
			break
		}
	}
	if handler != nil do return handler(params, s.user)
	if method == "resources/read" do return nil, {-32602, "Resource not found", nil}
	if method == "tools/call" || method == "prompts/get" do return nil, {-32602, "Unknown name", nil}
	return nil, {-32601, "Method not found", nil}
}

// Each call uses context.allocator. Use a request arena and serialize before resetting it.
dispatch :: proc(s: ^Server, value: json.Value) -> json.Object {
	msg := p.object(value)
	params := p.object(msg["params"])
	method := p.str(msg["method"])
	id := msg["id"]
	if "id" not_in msg && p.valid("JSONRPCNotification", msg) {
		if s.cancel != nil && p.valid("CancelledNotification", msg) do s.cancel(params, s.user)
		return nil
	}
	if !p.valid("JSONRPCRequest", msg) || "result" in msg || "error" in msg {
		return p.failure(id, -32600, "Invalid request")
	}
	schema, _ := p.schemas(method)
	if schema == "" do return p.failure(id, -32601, "Method not found")
	if !p.valid(schema, msg) do return p.failure(id, -32602, "Invalid params")
	version := p.str(p.object(params["_meta"])[p.VERSION_KEY])
	if version != p.VERSION {
		data := json.Object{"requested" = version, "supported" = json.Array{p.VERSION}}
		return p.failure(id, -32022, "Unsupported protocol version", data)
	}
	if method == "subscriptions/listen" {
		if s.listen == nil do return p.failure(id, -32601, "Method not found")
		err := s.listen(id, p.object(params["notifications"]), s.user)
		if err.code != 0 do return p.failure(id, err.code, err.message, err.data)
		// The host emitted the acknowledgement and owns the open stream.
		return nil
	}
	result, err := invoke(s, method, params)
	if err.code != 0 do return p.failure(id, err.code, err.message, err.data)
	if result == nil do return p.failure(id, -32603, "Missing handler result")
	if "resultType" not_in result do result["resultType"] = "complete"
	if p.str(result["resultType"]) == "complete" {
		switch method {
		case "server/discover", "tools/list", "prompts/list", "resources/list", "resources/templates/list", "resources/read":
			if "ttlMs" not_in result do result["ttlMs"] = i64(0)
			if "cacheScope" not_in result do result["cacheScope"] = "private"
		}
	}
	meta := p.object(result["_meta"])
	meta[p.SERVER_INFO] = json.Object{"name" = s.name, "version" = s.version}
	result["_meta"] = meta
	if !p.valid_result(method, result) do return p.failure(id, -32603, "Invalid handler result")
	if p.str(result["resultType"]) == "input_required" {
		required := missing(params, result)
		if len(required) > 0 {
			data := json.Object{"requiredCapabilities" = required}
			return p.failure(id, -32021, "Missing required client capability", data)
		}
	}
	return json.Object{"jsonrpc" = "2.0", "id" = id, "result" = result}
}

handle :: proc(s: ^Server, data: string) -> string {
	msg, ok := p.parse(data)
	if !ok do return p.encode(p.failure(nil, -32700, "Parse error"))
	reply := dispatch(s, msg)
	if reply == nil do return ""
	return p.encode(reply)
}
