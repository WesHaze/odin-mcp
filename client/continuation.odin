#+feature dynamic-literals
package client

import "core:encoding/json"
import p "../protocol"

// Build a follow-up request without interpreting server-supplied state.
follow_up :: proc(c: Client, previous, reply: json.Object, id: json.Value, answers: json.Object = nil) -> (json.Object, bool) {
	method := p.str(previous["method"])
	result := p.object(reply["result"])
	params := json.Object{}
	for k, v in p.object(previous["params"]) {
		if k != "inputResponses" && k != "requestState" do params[k] = v
	}
	switch classify(previous, reply) {
	case .Complete:
		switch method {
		case "resources/list", "resources/templates/list", "prompts/list", "tools/list":
			if "nextCursor" not_in result do return nil, false
			params["cursor"] = result["nextCursor"]
		case: return nil, false
		}
	case .Input_Required:
		if p.same_id(previous["id"], id) do return nil, false
		inputs := p.object(result["inputRequests"])
		if len(answers) != len(inputs) do return nil, false
		for k, v in inputs {
			schema: string
			switch p.str(p.object(v)["method"]) {
			case "roots/list": schema = "ListRootsResult"
			case "sampling/createMessage": schema = "CreateMessageResult"
			case "elicitation/create": schema = "ElicitResult"
			}
			if !p.valid(schema, answers[k]) do return nil, false
		}
		if len(inputs) > 0 do params["inputResponses"] = answers
		if "requestState" in result do params["requestState"] = result["requestState"]
	case .Error, .Invalid: return nil, false
	}
	return request(c, id, method, params)
}
