#+feature dynamic-literals
package main

import "core:encoding/json"
import "core:fmt"
import "core:mem/virtual"
import "core:os"
import native "core:http/server"
import p "mcp:protocol"
import "mcp:server"
import "mcp:transport/http"

echo :: proc(params: json.Object, user: rawptr) -> (json.Object, server.Error) {
	args := p.object(params["arguments"])
	value, ok := args["message"].(string)
	if !ok do return server.text("Expected a message string", true), {}
	return server.text(value), {}
}

// A short, finite subscription demonstrates SSE framing and completion.
subscribe :: proc(ctx: ^native.Ctx, id: json.Value, filter: json.Object, user: rawptr) {
	accepted := json.Object{}
	if enabled, ok := filter["toolsListChanged"].(bool); ok && enabled do accepted["toolsListChanged"] = true
	params := json.Object{"notifications" = accepted}
	http.send_event(ctx, p.subscription_message(id, "notifications/subscriptions/acknowledged", params))
	http.send_event(ctx, p.subscription_end(id))
	native.respond(ctx)
}

ready :: proc(s: ^native.Server, user: rawptr) {
	fmt.printf("http://127.0.0.1:%d/mcp\n", s.endpoint.port)
}

main :: proc() {
	original := context.allocator
	arena: virtual.Arena
	if virtual.arena_init_growing(&arena) != nil do os.exit(1)
	defer virtual.arena_destroy(&arena)
	context.allocator = virtual.arena_allocator(&arena)
	schema := json.Object{
		"type" = "object",
		"properties" = json.Object{"message" = json.Object{"type" = "string"}},
		"required" = json.Array{"message"},
	}
	tools := [?]server.Entry{
		{json.Object{"name" = "echo", "description" = "Return the message", "inputSchema" = schema}, echo},
	}
	s := server.Server{name = "echo", version = "1.0", tools = tools[:]}
	context.allocator = original
	port := 8080
	if len(os.args) > 1 && os.args[1] == "--ephemeral" do port = 0
	if err := http.listen(&s, port, {ready = ready, subscribe = subscribe}); err != nil {
		fmt.eprintln("HTTP server failed", err)
		os.exit(1)
	}
}
