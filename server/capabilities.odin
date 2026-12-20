#+feature dynamic-literals
package server

import "core:encoding/json"
import p "../protocol"

@(private)
missing :: proc(params, result: json.Object) -> json.Object {
	caps := p.object(p.object(params["_meta"])[p.CAPABILITIES])
	needed := json.Object{}
	for _, input in p.object(result["inputRequests"]) {
		req := p.object(input)
		args := p.object(req["params"])
		switch p.str(req["method"]) {
		case "roots/list":
			if "roots" not_in caps do needed["roots"] = json.Object{}
		case "sampling/createMessage":
			sampling := p.object(caps["sampling"])
			flags := json.Object{}
			if "tools" in args && "tools" not_in sampling do flags["tools"] = json.Object{}
			if p.str(args["includeContext"]) != "" && p.str(args["includeContext"]) != "none" && "context" not_in sampling do flags["context"] = json.Object{}
			if "sampling" not_in caps || len(flags) > 0 do needed["sampling"] = flags
		case "elicitation/create":
			mode := "url" if p.str(args["mode"]) == "url" else "form"
			available := p.object(caps["elicitation"])
			if mode not_in available && !(mode == "form" && "elicitation" in caps && len(available) == 0) {
				flags := p.object(needed["elicitation"])
				flags[mode] = json.Object{}
				needed["elicitation"] = flags
			}
		}
	}
	return needed
}
