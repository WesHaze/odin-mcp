# Changelog

Versions follow [Semantic Versioning](https://semver.org/). MCP revision dates are independent of library versions. Expect API changes during the 0.x series. Pin a tag or commit in production builds.

## Unreleased

- Renamed the Odin package at `mcp:protocol` to `mcp_protocol` so it can link alongside other libraries declaring `protocol`. The import path and local qualifiers are unchanged.

## 0.2.0-alpha.1 — 2026-12-20

- Added `mcp:transport/http` using Odin's native HTTP/1.1 server. Start a loopback listener or mount the handler chain in an existing server.
- Added exact Origin checks, an authorization hook, media negotiation, SSE response helpers and a runnable HTTP echo example.
- Added real loopback tests on Windows, Linux and macOS with the December 20 nightly. The existing stdio package still builds on dev-2026-12.

TLS, OAuth execution and cancellation of long-lived application work remain host responsibilities.

## 0.1.0-alpha.1 — 2026-12-20

First public preview for MCP 2026-07-28.

- Added a pure Odin server registry, a stdio pump and an echo tool.
- Added client request and response helpers, retries, pagination, caching decisions, progress, logging and subscriptions.
- Added Streamable HTTP header and body handling, SSE event framing and OAuth metadata helpers for host applications.
- Generated structural checks for 155 definitions and tested 131 upstream examples, 155 generated examples and 400 rejection cases.
- Added 15 behavior tests, a subprocess integration test and three-platform CI.

This preview leaves network transport hosting, OAuth execution, concurrency and legacy interoperability to applications. See [coverage and limitations](COVERAGE.md).
