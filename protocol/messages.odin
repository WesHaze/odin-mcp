#+feature dynamic-literals
package mcp_protocol

import "core:encoding/json"

// The paired names refer to definitions in the 2026-07-28 schema.
schemas :: proc(method: string) -> (request, result: string) {
	switch method {
	case "server/discover":          return "DiscoverRequest", "DiscoverResult"
	case "tools/list":               return "ListToolsRequest", "ListToolsResult"
	case "tools/call":               return "CallToolRequest", "CallToolResult"
	case "resources/list":           return "ListResourcesRequest", "ListResourcesResult"
	case "resources/templates/list": return "ListResourceTemplatesRequest", "ListResourceTemplatesResult"
	case "resources/read":           return "ReadResourceRequest", "ReadResourceResult"
	case "prompts/list":             return "ListPromptsRequest", "ListPromptsResult"
	case "prompts/get":              return "GetPromptRequest", "GetPromptResult"
	case "subscriptions/listen":     return "SubscriptionsListenRequest", "SubscriptionsListenResult"
	case "completion/complete":      return "CompleteRequest", "CompleteResult"
	}
	return "", ""
}

same_id :: proc(a, b: json.Value) -> bool {
	#partial switch value in a {
	case string:
		x, ok := b.(string)
		return ok && x == value
	case i64:
		x, ok := b.(i64)
		return ok && x == value
	case:
		return false
	}
}

failure :: proc(id: json.Value, code: i64, message: string, data: json.Value = nil) -> json.Object {
	err := json.Object{"code" = code, "message" = message}
	if data != nil do err["data"] = data
	out := json.Object{"jsonrpc" = "2.0", "error" = err}
	if valid("RequestId", id) do out["id"] = id
	return out
}

valid_result :: proc(method: string, result: json.Object) -> bool {
	_, schema := schemas(method)
	if schema == "" do return false
	switch str(result["resultType"]) {
	case "complete": return valid(schema, result)
	case "input_required":
		if method != "tools/call" && method != "resources/read" && method != "prompts/get" do return false
		return ("inputRequests" in result || "requestState" in result) && valid("InputRequiredResult", result)
	}
	return false
}

notification :: proc(method: string, params: json.Object) -> json.Object {
	return json.Object{"jsonrpc" = "2.0", "method" = method, "params" = params}
}
