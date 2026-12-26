#+feature dynamic-literals
package mcp_protocol

import "core:encoding/json"

Progress :: struct {
	token: json.Value,
	last: f64,
	started, ended: bool,
}

advance :: proc(state: ^Progress, value: f64, message := "") -> (json.Object, bool) {
	if state.ended || state.started && value <= state.last || !valid("ProgressToken", state.token) do return nil, false
	state.last, state.started = value, true
	params := json.Object{"progressToken" = state.token, "progress" = value, "message" = message}
	return notification("notifications/progress", params), true
}

LOG_LEVELS :: [?]string{"debug", "info", "notice", "warning", "error", "critical", "alert", "emergency"}

log_message :: proc(minimum, level: string, data: json.Value) -> (json.Object, bool) {
	enabled := false
	for name in LOG_LEVELS {
		if name == minimum do enabled = true
		if name == level && enabled {
			params := json.Object{"level" = level, "data" = data}
			return notification("notifications/message", params), true
		}
	}
	return nil, false
}

SUBSCRIPTION_ID :: "io.modelcontextprotocol/subscriptionId"

Subscription :: struct {
	id: json.Value,
	accepted: json.Object,
	closed: bool,
}

subscription_message :: proc(id: json.Value, method: string, fields: json.Object) -> json.Object {
	params := json.Object{"_meta" = json.Object{SUBSCRIPTION_ID = id}}
	for k, v in fields {
		if k != "_meta" do params[k] = v
	}
	return notification(method, params)
}

subscription_end :: proc(id: json.Value) -> json.Object {
	result := json.Object{"resultType" = "complete", "_meta" = json.Object{SUBSCRIPTION_ID = id}}
	return json.Object{"jsonrpc" = "2.0", "id" = id, "result" = result}
}

// Check correlation and opt-in before exposing an event to the caller.
receive :: proc(s: ^Subscription, msg: json.Object) -> bool {
	if s.closed || !valid("ServerNotification", msg) do return false
	params := object(msg["params"])
	if !same_id(s.id, object(params["_meta"])[SUBSCRIPTION_ID]) do return false
	method := str(msg["method"])
	if s.accepted == nil {
		if method != "notifications/subscriptions/acknowledged" do return false
		s.accepted = object(params["notifications"])
		return true
	}
	key: string
	switch method {
	case "notifications/resources/list_changed": key = "resourcesListChanged"
	case "notifications/prompts/list_changed": key = "promptsListChanged"
	case "notifications/tools/list_changed": key = "toolsListChanged"
	case "notifications/resources/updated":
		for uri in array(s.accepted["resourceSubscriptions"]) {
			if str(uri) == str(params["uri"]) do return true
		}
		return false
	case: return false
	}
	enabled, _ := s.accepted[key].(bool)
	return enabled
}

// An application cache must additionally match endpoint, method and parameters.
fresh :: proc(result, params: json.Object, elapsed_ms: i64, same_authorization: bool) -> bool {
	if elapsed_ms < 0 || "inputResponses" in params || "requestState" in params do return false
	if !valid("CacheableResult", result) || str(result["resultType"]) != "complete" do return false
	return elapsed_ms < result["ttlMs"].(i64) && (same_authorization || str(result["cacheScope"]) == "public")
}
