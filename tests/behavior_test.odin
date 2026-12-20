#+feature dynamic-literals
package tests

import "core:encoding/json"
import "core:testing"
import "../client"
import p "../protocol"
import "../server"
import "../transport"

@(test)
http_binding :: proc(t: ^testing.T) {
	context.allocator = context.temp_allocator
	s: server.Server
	req, ok := client.request(C, "a", "resources/read", json.Object{"uri" = "file:///a"})
	expect(t, ok)
	h := transport.headers(req)
	body := p.encode(req)
	origin := "https://example.org"
	status, response := transport.post(&s, h, body, &origin, nil)
	expect(t, status == 403)
	h.name = "=?base64?ZmlsZTovLy9h?="
	status, response = transport.post(&s, h, body, &origin, []string{origin})
	resource_error, valid := p.parse(response)
	expect(t, valid && p.number(p.object(p.object(resource_error)["error"])["code"]) == -32602)
	h.name = "file:///b"
	status, response = transport.post(&s, h, body, &origin, []string{origin})
	msg, parsed := p.parse(response)
	expect(t, parsed && status == 400 && p.valid("HeaderMismatchError", msg))
	req, _ = client.request(C, i64(2), "server/discover")
	status, response = transport.post(&s, transport.headers(req), p.encode(req), nil, nil)
	msg, parsed = p.parse(response)
	expect(t, parsed && status == 200 && p.valid("DiscoverResultResponse", msg))
	expect(t, transport.header_value("Hello, 世界") == "=?base64?SGVsbG8sIOS4lueVjA==?=")
	expect(t, transport.header_value(" padded ") == "=?base64?IHBhZGRlZCA=?=")
	expect(t, transport.header_value("=?base64?literal?=") == "=?base64?PT9iYXNlNjQ/bGl0ZXJhbD89?=")
}

@(test)
progress_and_sse :: proc(t: ^testing.T) {
	context.allocator = context.temp_allocator
	state := p.Progress{token = "job"}
	first, ok := p.advance(&state, 0)
	expect(t, ok)
	frame := transport.event(first)
	msg, read := transport.read_event(frame)
	expect(t, read && p.valid("ProgressNotification", msg))
	_, ok = p.advance(&state, 0)
	expect(t, !ok)
	_, ok = p.advance(&state, 1)
	expect(t, ok)
	state.ended = true
	_, ok = p.advance(&state, 2)
	expect(t, !ok)
	msg, read = transport.read_event(": heartbeat\r\n\r\n")
	expect(t, read && msg == nil)
	_, read = transport.read_event("data: [bad]\n\n")
	expect(t, !read)
	_, ok = p.log_message("warning", "info", "quiet")
	expect(t, !ok)
	log, emit := p.log_message("warning", "error", "failed")
	expect(t, emit && p.valid("LoggingMessageNotification", log))
}

@(test)
subscriptions :: proc(t: ^testing.T) {
	context.allocator = context.temp_allocator
	filter := json.Object{"toolsListChanged" = true}
	req, ok := client.request(C, "sub", "subscriptions/listen", json.Object{"notifications" = filter})
	expect(t, ok)
	s := p.Subscription{id = req["id"]}
	meta := json.Object{p.SUBSCRIPTION_ID = "sub"}
	changed := p.notification("notifications/tools/list_changed", json.Object{"_meta" = meta})
	ack := p.notification("notifications/subscriptions/acknowledged", json.Object{"_meta" = meta, "notifications" = filter})
	expect(t, !p.receive(&s, changed))
	expect(t, p.receive(&s, ack))
	expect(t, p.receive(&s, changed))
	expect(t, !p.receive(&s, ack))
	meta[p.SUBSCRIPTION_ID] = "other"
	expect(t, !p.receive(&s, changed))
}

@(test)
listen_lifecycle :: proc(t: ^testing.T) {
	context.allocator = context.temp_allocator
	sub := p.Subscription{id = "sub"}
	s := server.Server{user = &sub}
	s.listen = proc(id: json.Value, filter: json.Object, user: rawptr) -> server.Error {
		params := json.Object{"notifications" = filter}
		ack := p.subscription_message(id, "notifications/subscriptions/acknowledged", params)
		if !p.receive((^p.Subscription)(user), ack) do return {-32603, "ack failed", nil}
		return {}
	}
	filter := json.Object{"resourceSubscriptions" = json.Array{"file:///a"}}
	req, ok := client.request(C, sub.id, "subscriptions/listen", json.Object{"notifications" = filter})
	expect(t, ok && server.dispatch(&s, req) == nil)
	for uri, i in ([]string{"file:///a", "file:///b"}) {
		event := p.subscription_message(sub.id, "notifications/resources/updated", json.Object{"uri" = uri})
		expect(t, p.receive(&sub, event) == (i == 0))
	}
	expect(t, client.classify(req, p.subscription_end(sub.id)) == .Complete)
}

@(test)
pagination_and_cache :: proc(t: ^testing.T) {
	context.allocator = context.temp_allocator
	s: server.Server
	req, _ := client.request(C, i64(1), "resources/list")
	reply := server.dispatch(&s, req)
	result := p.object(reply["result"])
	result["ttlMs"] = i64(10)
	result["nextCursor"] = "?opaque/+"
	reply["result"] = result
	next, ok := client.follow_up(C, req, reply, i64(2))
	expect(t, ok && p.str(p.object(next["params"])["cursor"]) == "?opaque/+")
	expect(t, p.fresh(result, nil, 9, true))
	expect(t, !p.fresh(result, nil, 10, true))
	expect(t, !p.fresh(result, nil, 1, false))
	result["cacheScope"] = "public"
	expect(t, p.fresh(result, nil, 1, false))
	expect(t, !p.fresh(result, json.Object{"requestState" = "x"}, 1, true))
}

@(test)
authorization_helpers :: proc(t: ^testing.T) {
	context.allocator = context.temp_allocator
	origin := "https://auth.example"
	resources := client.resource_metadata(origin, "/mcp", "")
	expect(t, resources[0] == "https://auth.example/.well-known/oauth-protected-resource/mcp")
	expect(t, len(client.resource_metadata(origin, "/mcp", origin)) == 1)
	issuers := client.issuer_metadata(origin, "/tenant")
	expect(t, len(issuers) == 3 && issuers[2] == "https://auth.example/tenant/.well-known/openid-configuration")
	meta := json.Object{"issuer" = origin, "code_challenge_methods_supported" = json.Array{"S256"}}
	expect(t, client.supports_s256(origin, meta))
	expect(t, !client.supports_s256("https://AUTH.example", meta))
	expect(t, !client.issuer_matches(origin, nil, true))
	expect(t, client.issuer_matches(origin, &origin, true))
	expect(t, !client.issuer_matches("https://auth.example/", &origin, false))
	expect(t, client.registration(true, meta, true) == .Pre_Registered)
	meta["registration_endpoint"] = origin
	expect(t, client.registration(false, meta, false) == .Dynamic)
	meta["client_id_metadata_document_supported"] = true
	expect(t, client.registration(false, meta, true) == .Metadata_Document)
}

request_roots :: proc(params: json.Object, user: rawptr) -> (json.Object, server.Error) {
	if "inputResponses" in params do return server.text("received"), {}
	input := json.Object{"method" = "roots/list"}
	return json.Object{
		"resultType" = "input_required",
		"requestState" = "opaque",
		"inputRequests" = json.Object{"a" = input},
	}, {}
}

@(test)
capabilities_and_retry :: proc(t: ^testing.T) {
	context.allocator = context.temp_allocator
	tools := [?]server.Entry{{json.Object{"name" = "find"}, request_roots}}
	s := server.Server{tools = tools[:]}
	params := json.Object{"name" = "find"}
	req, _ := client.request(C, i64(1), "tools/call", params)
	reply := server.dispatch(&s, req)
	expect(t, p.valid("MissingRequiredClientCapabilityError", reply))
	c := C
	c.capabilities = json.Object{"roots" = json.Object{}}
	req, _ = client.request(c, i64(2), "tools/call", params)
	reply = server.dispatch(&s, req)
	expect(t, client.classify(req, reply) == .Input_Required)
	_, ok := client.follow_up(c, req, reply, i64(3), nil)
	expect(t, !ok)
	answers := json.Object{"a" = json.Object{"roots" = json.Array{}}}
	_, ok = client.follow_up(c, req, reply, i64(2), answers)
	expect(t, !ok)
	next, ready := client.follow_up(c, req, reply, i64(3), answers)
	expect(t, ready && p.str(p.object(next["params"])["requestState"]) == "opaque")
	expect(t, client.classify(next, server.dispatch(&s, next)) == .Complete)
}
