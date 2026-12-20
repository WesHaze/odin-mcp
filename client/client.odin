#+feature dynamic-literals
// Stateless request and reply helpers. The caller owns transport and ID lifetimes.
package client

import "core:encoding/json"
import p "../protocol"

Client :: struct {
	name, version: string,
	capabilities:  json.Object,
}

// Copies the parameter and metadata maps. Nested values are borrowed.
request :: proc(c: Client, id: json.Value, method: string, params: json.Object = nil) -> (json.Object, bool) {
	meta := json.Object{}
	for k, v in p.object(params["_meta"]) do meta[k] = v
	meta[p.VERSION_KEY] = p.VERSION
	meta[p.CLIENT_INFO] = json.Object{"name" = c.name, "version" = c.version}
	meta[p.CAPABILITIES] = c.capabilities if c.capabilities != nil else json.Object{}
	body := json.Object{}
	for k, v in params do body[k] = v
	body["_meta"] = meta
	msg := json.Object{"jsonrpc" = "2.0", "method" = method, "params" = body, "id" = id}
	schema, _ := p.schemas(method)
	return msg, p.valid(schema, msg)
}

Reply :: enum {Invalid, Complete, Input_Required, Error}

classify :: proc(req, reply: json.Object) -> Reply {
	if !p.same_id(req["id"], reply["id"]) || "method" in reply do return .Invalid
	if "error" in reply {
		if "result" in reply || !p.valid("JSONRPCErrorResponse", reply) do return .Invalid
		return .Error
	}
	if !p.valid("JSONRPCResultResponse", reply) do return .Invalid
	result := p.object(reply["result"])
	if "resultType" not_in result {
		copy := json.Object{"resultType" = "complete"}
		for k, v in result do copy[k] = v
		result = copy
	}
	if !p.valid_result(p.str(req["method"]), result) do return .Invalid
	return .Input_Required if p.str(result["resultType"]) == "input_required" else .Complete
}

cancel :: proc(id: json.Value, reason := "") -> json.Object {
	return p.notification("notifications/cancelled", json.Object{"requestId" = id, "reason" = reason})
}
