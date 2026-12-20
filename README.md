# odin-mcp

[![CI](https://github.com/WesHaze/odin-mcp/actions/workflows/ci.yml/badge.svg)](https://github.com/WesHaze/odin-mcp/actions/workflows/ci.yml)

Build a Model Context Protocol server in Odin or add MCP message handling to an existing application. The library uses Odin's standard library and compiles into your program. No DLL, package manager or code generation step is needed by consumers.

This alpha targets [MCP 2026-07-28](https://modelcontextprotocol.io/specification/2026-07-28) and includes native HTTP/1.1 and stdio servers plus client message helpers.

[Releases](https://github.com/WesHaze/odin-mcp/releases) · [Coverage and limits](COVERAGE.md) · [Changelog](CHANGELOG.md) · [Contributing](CONTRIBUTING.md) · [Security](SECURITY.md)

## Known limitations

**The HTTP example is unauthenticated and intended for local use.** Keep it on loopback. Before exposing tools to other users, review the [security guide](SECURITY.md).

- **TLS and OAuth** — The listener serves plain HTTP. Terminate TLS in a reverse proxy or host application. Your application must handle OAuth, validate tokens and enforce permissions. `Options.authorize` is a hook for your access checks.
- **Cancellation and concurrency** — Stdio processes one request at a time and cannot interrupt a running handler. The HTTP listener uses one event-loop thread. Your application must schedule long-running work, cancel it on disconnect and clean up open streams.
- **Client transport** — The client helpers build and validate messages. Your application manages subprocesses, HTTP connections and incoming SSE streams.
- **Compatibility** — Clients that require the older `initialize` handshake need an adapter. Full interoperability with independent MCP implementations remains unverified.

See the [coverage matrix](COVERAGE.md) for what CI tests and which behaviors remain unverified.

## Try the echo tool

With Odin dev-2026-12, run from the repository root.

```sh
odin run examples/echo -collection:mcp=.
```

Paste this request as one line and press Enter.

```json
{"jsonrpc":"2.0","id":1,"method":"tools/call","params":{"name":"echo","arguments":{"message":"Hello from Odin"},"_meta":{"io.modelcontextprotocol/protocolVersion":"2026-07-28","io.modelcontextprotocol/clientCapabilities":{}}}}
```

The first content block in the result contains `Hello from Odin`. The process reads until EOF. Reserve stdout for MCP frames.

## Run the native HTTP server

Use an [Odin build](https://odin-lang.org/docs/nightly/) containing [core:http/server](https://pkg.odin-lang.org/core/http/server/). CI tests the December 20, 2026 nightly. The December monthly compiler still works for stdio.

```sh
odin run examples/http_echo -collection:mcp=.
```

The example binds to `http://127.0.0.1:8080/mcp`. Try discovery in a second terminal.

```powershell
$headers = @{
    Accept = 'application/json, text/event-stream'
    'Mcp-Method' = 'server/discover'
    'MCP-Protocol-Version' = '2026-07-28'
}
$body = '{"jsonrpc":"2.0","id":1,"method":"server/discover","params":{"_meta":{"io.modelcontextprotocol/protocolVersion":"2026-07-28","io.modelcontextprotocol/clientCapabilities":{}}}}'
Invoke-RestMethod -Uri http://127.0.0.1:8080/mcp -Method Post -Headers $headers -ContentType application/json -Body $body
```

### Add HTTP to an existing application

```odin
package main

import "core:fmt"
import "mcp:server"
import "mcp:transport/http"

main :: proc() {
    service := server.Server{name = "demo", version = "1.0"}
    if err := http.listen(&service, 8080); err != nil {
        fmt.eprintln(err)
    }
}
```

See the [HTTP echo server](examples/http_echo/main.odin) for tool registration, an OS-assigned port and a finite SSE subscription. The listener runs on one thread. Keep handlers short. Allocate the registry in durable storage and use the standard allocator when starting the listener.

`http.listen` binds to loopback. Requests with an Origin header are denied unless it matches an entry in `Options.allowed_origins`. Requests without Origin are allowed by default. Supply `Options.authorize` before exposing sensitive tools. The example has no credentials, TLS or OAuth flow.

For an existing Odin HTTP server, create an `http.Endpoint` and retain the array from `http.handlers(&endpoint)` for the server lifetime. The chain checks the request, buffers the body under the host's limits and dispatches it. `Options.subscribe` owns the SSE response. Send the acknowledgement first, use `http.send_event` with a completion callback for backpressure, then finish with the native server's `respond`. Host code manages disconnects and cleanup.

## Share a checkout between projects

```sh
git clone --branch v0.2.0-alpha.1 https://github.com/WesHaze/odin-mcp.git ../odin-mcp
odin build . -collection:mcp=../odin-mcp
```

Use `import "mcp:server"` and `import "mcp:transport"` as in the [echo example](examples/echo/main.odin). The collection path is relative to the build directory. Use an absolute path for a shared checkout.

## Packages

| Import | Entry points |
| --- | --- |
| `mcp:server` | Register tools, resources, templates and prompts in a Server. Use dispatch for JSON values or handle for strings. |
| `mcp:client` | Construct requests with per-call metadata, classify replies by method and ID, and create cancellations. |
| `mcp:protocol` | Parse and encode JSON, validate values against named MCP definitions. |
| `mcp:transport` | Run a blocking newline-delimited stdio loop. |
| `mcp:transport/http` | Listen on loopback or mount an endpoint in Odin's native HTTP server. |

## Integrating with a host

Client code builds a JSON object with `client.request`, checks its success flag and transmits `protocol.encode` of that object. Keep the request alive until `client.classify` accepts its matching reply. A multi-round trip or paginated result can be continued with `client.follow_up`. Allocate a new ID each time.

For a different HTTP stack, use the lower-level transport adapter. Check authentication, media types and size limits first. Reject duplicate headers. Map MCP-Protocol-Version, Mcp-Method and Mcp-Name to `transport.Headers`. Pass lower-case Mcp-Param headers separately to `transport.post`. Return the status and JSON body it supplies. Leave a successful subscription stream open when the listen callback takes ownership. The callback must send the acknowledgement before other events and copy retained data. Use `transport.event` and `transport.read_event` for complete SSE events. Clients can use `transport.parameters` to validate header annotations and build parameter headers. Exclude invalid definitions.

## Ownership

The caller owns the server, registry slices and user pointer. They must outlive the pump. The pump allocates a fresh working set per frame and releases it after writing the response. Handlers should return fresh result maps and copy anything retained beyond a call into durable storage. Direct API callers should set `context.allocator` to a request arena and reset it after serialization. Nested JSON values can be borrowed and shared.

## License

MIT for original code. The [generated checks](protocol/schema.odin) derive from the [upstream schema](https://github.com/modelcontextprotocol/modelcontextprotocol/tree/4f01812225e7f3862d9ebf19de6b8e173e253102/schema/2026-07-28). See [upstream licensing](LICENSE.mcp) for those portions.
