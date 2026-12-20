# odin-mcp

[![CI](https://github.com/WesHaze/odin-mcp/actions/workflows/ci.yml/badge.svg)](https://github.com/WesHaze/odin-mcp/actions/workflows/ci.yml)

Build a Model Context Protocol server in Odin or add MCP message handling to an existing application. The library uses Odin's standard library and compiles into your program. No DLL, package manager or code generation step is needed by consumers.

Targets [MCP 2026-07-28](https://modelcontextprotocol.io/specification/2026-07-28). Experimental, with a blocking stdio server and transport-independent client helpers. No legacy initialization handshake. Clients limited to earlier revisions will need an adapter.

[Releases](https://github.com/WesHaze/odin-mcp/releases) · [Coverage and limits](COVERAGE.md) · [Changelog](CHANGELOG.md) · [Contributing](CONTRIBUTING.md) · [Security](SECURITY.md)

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

## Share a checkout between projects

```sh
git clone --branch v0.1.0-alpha.1 https://github.com/WesHaze/odin-mcp.git ../odin-mcp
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

## Integrating with a host

Client code builds a JSON object with `client.request`, checks its success flag and transmits `protocol.encode` of that object. Keep the request alive until `client.classify` accepts its matching reply. A multi-round trip or paginated result can be continued with `client.follow_up`. Allocate a new ID each time.

For HTTP, supply your own listener. Check authentication, media types and size limits first. Reject duplicate headers. Map MCP-Protocol-Version, Mcp-Method and Mcp-Name to `transport.Headers`. Pass lower-case Mcp-Param headers separately to `transport.post`. Return the status and JSON body it supplies. Leave a successful subscription stream open when the listen callback takes ownership. The callback must send the acknowledgement before other events and copy retained data. Use `transport.event` and `transport.read_event` for complete SSE events. Clients can use `transport.parameters` to validate header annotations and build parameter headers. Exclude invalid definitions.

## Ownership

The caller owns the server, registry slices and user pointer. They must outlive the pump. The pump allocates a fresh working set per frame and releases it after writing the response. Handlers should return fresh result maps and copy anything retained beyond a call into durable storage. Direct API callers should set `context.allocator` to a request arena and reset it after serialization. Nested JSON values can be borrowed and shared.

## License

MIT for original code. The [generated checks](protocol/schema.odin) derive from the [upstream schema](https://github.com/modelcontextprotocol/modelcontextprotocol/tree/4f01812225e7f3862d9ebf19de6b8e173e253102/schema/2026-07-28). See [upstream licensing](LICENSE.mcp) for those portions.
