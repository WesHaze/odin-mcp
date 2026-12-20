#+feature dynamic-literals
package tests

import "core:encoding/json"
import "core:testing"
import "../client"
import p "../protocol"
import "../server"
import "../transport"

read :: proc(params: json.Object, user: rawptr) -> (json.Object, server.Error) {
	item := json.Object{"uri" = params["uri"], "text" = "document"}
	return json.Object{"contents" = json.Array{item}}, {}
}

prompt :: proc(params: json.Object, user: rawptr) -> (json.Object, server.Error) {
	content := json.Object{"type" = "text", "text" = "hello"}
	item := json.Object{"role" = "user", "content" = content}
	return json.Object{"messages" = json.Array{item}}, {}
}

complete :: proc(params: json.Object, user: rawptr) -> (json.Object, server.Error) {
	return json.Object{"completion" = json.Object{"values" = json.Array{"hello"}}}, {}
}

@(test)
registry :: proc(t: ^testing.T) {
	context.allocator = context.temp_allocator
	resources := [?]server.Entry{{json.Object{"name" = "a", "uri" = "file:///a"}, read}}
	templates := [?]json.Object{{"name" = "file", "uriTemplate" = "file:///{name}"}}
	prompts := [?]server.Entry{{json.Object{"name" = "greet"}, prompt}}
	s := server.Server{
		resources = resources[:], templates = templates[:], prompts = prompts[:],
		read_template = read, complete = complete,
	}
	methods := [?]string{
		"resources/list", "resources/templates/list", "prompts/list",
		"resources/read", "resources/read", "prompts/get", "completion/complete",
	}
	params := [?]json.Object{
		nil, nil, nil, {"uri" = "file:///a"}, {"uri" = "file:///b"}, {"name" = "greet"},
		{
			"ref" = json.Object{"type" = "ref/prompt", "name" = "greet"},
			"argument" = json.Object{"name" = "language", "value" = "he"},
		},
	}
	empty: server.Server
	missing, _ := client.request(C, "read", "resources/read", params[3])
	err := server.dispatch(&empty, missing)
	expect(t, p.number(p.object(err["error"])["code"]) == -32602)
	for method, i in methods {
		req, ok := client.request(C, i64(i), method, params[i])
		expect(t, ok && client.classify(req, server.dispatch(&s, req)) == .Complete, method)
	}
}

@(test)
annotation_constraints :: proc(t: ^testing.T) {
	context.allocator = context.temp_allocator
	prop := json.Object{"type" = "integer", "x-mcp-header" = "Key"}
	obj := json.Object{"properties" = json.Object{"number" = prop}}
	schema := json.Object{"properties" = json.Object{"nested" = obj}}
	args := json.Object{"nested" = json.Object{"number" = i64(42)}}
	h, ok := transport.parameters(schema, args)
	expect(t, ok && h["mcp-param-key"] == "42")
	_, ok = transport.parameters(json.Object{"items" = obj}, nil)
	expect(t, !ok)
	_, ok = transport.parameters(json.Object{"properties" = json.Object{"a" = prop, "b" = prop}}, nil)
	expect(t, !ok)
	_, ok = transport.parameters(obj, json.Object{"number" = i64(9007199254740992)})
	expect(t, !ok)
	prop["x-mcp-header"] = "Bad\r\nHeader"
	_, ok = transport.parameters(obj, nil)
	expect(t, !ok)
}

@(test)
cancel_callback :: proc(t: ^testing.T) {
	context.allocator = context.temp_allocator
	called := false
	s := server.Server{user = &called}
	s.cancel = proc(params: json.Object, user: rawptr) {
		(^bool)(user)^ = p.same_id(params["requestId"], "job")
	}
	expect(t, server.handle(&s, p.encode(client.cancel("job"))) == "")
	expect(t, called)
}

@(test)
completion_limit :: proc(t: ^testing.T) {
	context.allocator = context.temp_allocator
	values := json.Array{}
	for _ in 0..<101 do append(&values, "option")
	result := json.Object{"completion" = json.Object{"values" = values}, "resultType" = "complete"}
	expect(t, !p.valid_result("completion/complete", result))
}
