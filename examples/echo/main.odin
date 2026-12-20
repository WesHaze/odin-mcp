#+feature dynamic-literals
package main

import "core:encoding/json"
import "core:os"
import p "mcp:protocol"
import "mcp:server"
import "mcp:transport"

echo :: proc(params: json.Object, user: rawptr) -> (json.Object, server.Error) {
	args := p.object(params["arguments"])
	value, ok := args["message"].(string)
	if !ok do return server.text("Expected a message string", true), {}
	return server.text(value), {}
}

main :: proc() {
	context.allocator = context.temp_allocator
	schema := json.Object{
		"type" = "object",
		"properties" = json.Object{"message" = json.Object{"type" = "string"}},
		"required" = json.Array{"message"},
	}
	tools := [?]server.Entry{
		{json.Object{"name" = "echo", "description" = "Return the message", "inputSchema" = schema}, echo},
	}
	s := server.Server{name = "echo", version = "1.0", tools = tools[:]}
	if !transport.serve(&s) do os.exit(1)
}
