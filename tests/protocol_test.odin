#+feature dynamic-literals
package tests

import "core:encoding/json"
import "core:testing"
import "../client"
import p "../protocol"
import "../server"

C :: client.Client{name = "test", version = "1"}
expect :: testing.expect

@(test)
discovery_and_catalogs :: proc(t: ^testing.T) {
	context.allocator = context.temp_allocator
	s := server.Server{name = "demo", version = "1"}
	for method in ([]string{"server/discover", "resources/list", "resources/templates/list", "tools/list", "prompts/list"}) {
		req, ok := client.request(C, i64(0), method)
		expect(t, ok)
		reply, parsed := p.parse(server.handle(&s, p.encode(req)))
		expect(t, parsed)
		expect(t, client.classify(req, p.object(reply)) == .Complete, method)
		result := p.object(p.object(reply)["result"])
		expect(t, p.str(result["cacheScope"]) == "private")
		expect(t, p.number(result["ttlMs"]) == 0)
	}
}

@(test)
errors :: proc(t: ^testing.T) {
	context.allocator = context.temp_allocator
	s: server.Server
	for input, i in ([]string{"{", "[]", "null", `{"jsonrpc":"2.0","method":"x","id":null}`, `{"jsonrpc":"2.0","method":"x","id":1}`, `{"jsonrpc":"2.0","method":"tools/call","id":1}`}) {
		reply, ok := p.parse(server.handle(&s, input))
		expect(t, ok && p.valid("JSONRPCErrorResponse", reply))
		codes := [?]f64{-32700, -32600, -32600, -32600, -32601, -32602}
		expect(t, p.number(p.object(p.object(reply)["error"])["code"]) == codes[i], input)
	}
	for invalid in ([]string{"{}\x00", "{'jsonrpc':1}", "\xff", "[1,]", "{}{}"}) {
		_, ok := p.parse(invalid)
		expect(t, !ok, invalid)
	}
}

@(test)
version_and_ids :: proc(t: ^testing.T) {
	context.allocator = context.temp_allocator
	s: server.Server
	req, ok := client.request(C, "1", "tools/list")
	expect(t, ok)
	meta := p.object(p.object(req["params"])["_meta"])
	meta[p.VERSION_KEY] = "unknown"
	reply := server.dispatch(&s, req)
	expect(t, p.valid("UnsupportedProtocolVersionError", reply))
	expect(t, client.classify(req, reply) == .Error)
	reply["id"] = i64(1)
	expect(t, client.classify(req, reply) == .Invalid)
	expect(t, !p.same_id(nil, nil))
	expect(t, server.dispatch(&s, client.cancel("1")) == nil)
}

@(test)
input_round_trip :: proc(t: ^testing.T) {
	context.allocator = context.temp_allocator
	for m in ([]string{"roots/list", "elicitation/create", "sampling/createMessage"}) {
		params := json.Object{}
		if m == "elicitation/create" {
			params["message"] = "Confirm"
			params["requestedSchema"] = json.Object{"type" = "object", "properties" = json.Object{}}
		}
		if m == "sampling/createMessage" {
			params["messages"] = json.Array{}
			params["maxTokens"] = i64(10)
		}
		input := json.Object{"method" = m, "params" = params}
		result := json.Object{"resultType" = "input_required", "inputRequests" = json.Object{"a" = input}}
		expect(t, p.valid_result("tools/call", result), m)
		expect(t, !p.valid_result("tools/list", result))
	}
	expect(t, !p.valid_result("tools/call", json.Object{"resultType" = "input_required"}))
}
