// Native MCP endpoint for Odin's HTTP/1.1 server.
package http

import "core:encoding/json"
import native "core:http/server"
import "core:strings"
import "core:strconv"
import "core:nbio"
import "../../server"
import transport ".."

Options :: struct {
	// Exact request target. Defaults to /mcp.
	path: string,
	allowed_origins: []string,
	// Called after binding, including when port 0 requests an OS-assigned port.
	ready: proc(s: ^native.Server, user: rawptr),
	// Inspect credentials before reading the body. Return false to deny access.
	authorize: proc(ctx: ^native.Ctx, user: rawptr) -> bool,
	// Takes ownership of the HTTP response and must acknowledge before sending events.
	subscribe: proc(ctx: ^native.Ctx, id: json.Value, filter: json.Object, user: rawptr),
	user: rawptr,
}

Endpoint :: struct {
	service: ^server.Server,
	options: Options,
}

// Keep the endpoint and returned array alive until the server stops.
handlers :: proc(endpoint: ^Endpoint) -> [3]native.Handler {
	return {native.handler(endpoint, guard), native.body_parser, native.handler(endpoint, process)}
}

// Bind only to the loopback interface. Use handlers to embed in an existing server.
listen :: proc(service: ^server.Server, port := 8080, options: Options = {}) -> native.Error {
	ep := Endpoint{service, options}
	chain := handlers(&ep)
	s := native.server_make({handlers = chain[:], thread_count = 1, port = port})
	native.listen(&s) or_return
	defer native.server_destroy(&s)
	if options.ready != nil do options.ready(&s, options.user)
	if err := native.serve(&s); err != nil {
		switch e in err {
		case native.General_Error: return e
		case nbio.Accept_Error: return e
		}
	}
	return nil
}

@(private)
reject :: proc(ctx: ^native.Ctx, status: native.Status) {
	ctx.res.status = status
	native.respond(ctx)
}

@(private)
media :: proc(value: string) -> string {
	i := strings.index(value, ";")
	return strings.trim_space(value[:i] if i >= 0 else value)
}

@(private)
accepts :: proc(value: string) -> bool {
	has_json, has_sse := false, false
	for item in strings.split(value, ",") {
		if strings.trim_space(item) == "" do continue
		parts := strings.split(item, ";")
		enabled := true
		for option in parts[1:] {
			q := strings.trim_space(option)
			if len(q) >= 2 && strings.equal_fold(q[:2], "q=") {
				weight, ok := strconv.parse_f64(q[2:])
				if !ok || !(weight > 0 && weight <= 1) do enabled = false
			}
		}
		if !enabled do continue
		kind := strings.trim_space(parts[0])
		if strings.equal_fold(kind, "application/json") do has_json = true
		if strings.equal_fold(kind, "text/event-stream") do has_sse = true
	}
	return has_json && has_sse
}

@(private)
Request :: struct {
	headers: transport.Headers,
	parameters: transport.Parameters,
}

@(private)
guard :: proc(data: rawptr, ctx: ^native.Ctx, next: []native.Handler) {
	context.allocator = native.transaction_allocator(ctx)
	ep := (^Endpoint)(data)
	opts := ep.options
	target := opts.path if opts.path != "" else "/mcp"
	if ctx.req.line.target != target {
		reject(ctx, .Not_Found)
		return
	}
	seen := make(map[string]string)
	params := make(transport.Parameters)
	index := 0
	for {
		key, value, ok := native.headers_iter(&ctx.req.headers, &index)
		if !ok do break
		name := strings.to_lower(key)
		if name in seen {
			if name == "accept" {
				seen[name] = strings.concatenate({seen[name], ",", value})
				continue
			}
			if strings.has_prefix(name, "mcp-") || name == "origin" || name == "content-type" || name == "authorization" {
				reject(ctx, .Bad_Request)
				return
			}
		}
		seen[name] = value
		if strings.has_prefix(name, "mcp-param-") do params[name] = value
	}
	if origin, present := seen["origin"]; present {
		trusted := false
		for allowed in opts.allowed_origins {
			if origin == allowed && origin != "null" && origin != "" do trusted = true
		}
		if !trusted {
			reject(ctx, .Forbidden)
			return
		}
	}
	if ctx.req.line.method != .Post {
		native.set_header(ctx, "Allow", "POST")
		reject(ctx, .Method_Not_Allowed)
		return
	}
	if opts.authorize != nil && !opts.authorize(ctx, opts.user) {
		reject(ctx, .Unauthorized)
		return
	}
	if !strings.equal_fold(media(seen["content-type"]), "application/json") {
		reject(ctx, .Unsupported_Media_Type)
		return
	}
	if !accepts(seen["accept"]) {
		reject(ctx, .Not_Acceptable)
		return
	}
	h := transport.Headers{seen["mcp-protocol-version"], seen["mcp-method"], seen["mcp-name"]}
	// HTTP cancellation is signalled by disconnecting the stream.
	if h.method == "notifications/cancelled" {
		reject(ctx, .Bad_Request)
		return
	}
	native.context_add(ctx, Request{h, params})
	native.handle(next, ctx)
}

@(private)
Stream :: struct {
	ctx: ^native.Ctx,
	options: Options,
}

@(private)
open_stream :: proc(id: json.Value, filter: json.Object, user: rawptr) -> server.Error {
	stream := (^Stream)(user)
	native.set_header(stream.ctx, "Content-Type", "text/event-stream")
	native.set_header(stream.ctx, "Cache-Control", "no-store")
	stream.options.subscribe(stream.ctx, id, filter, stream.options.user)
	return {}
}

@(private)
process :: proc(data: rawptr, ctx: ^native.Ctx) {
	context.allocator = native.transaction_allocator(ctx)
	ep := (^Endpoint)(data)
	req := native.context_get(ctx, Request)
	body, ok := native.body_parser_collect(ctx)
	if !ok || req == nil {
		reject(ctx, .Bad_Request)
		return
	}
	service := ep.service^
	service.listen = nil
	stream := Stream{ctx, ep.options}
	if ep.options.subscribe != nil {
		service.listen = open_stream
		if req.headers.method == "subscriptions/listen" do service.user = &stream
	}
	status, response := transport.post(&service, req.headers, string(body), nil, nil, req.parameters)
	if status == 200 && response == "" do return
	ctx.res.status = native.Status(status)
	if response != "" do native.set_header(ctx, "Content-Type", "application/json")
	native.respond_bytes(ctx, transmute([]byte)response)
}

// Chain writes through on_sent. End a stream with native.respond(ctx).
send_event :: proc(ctx: ^native.Ctx, msg: json.Object, on_sent: native.Send_Callback = nil) {
	context.allocator = native.transaction_allocator(ctx)
	frame := transport.event(msg)
	native.send_chunk(ctx, {transmute([]byte)frame}, on_sent)
}
