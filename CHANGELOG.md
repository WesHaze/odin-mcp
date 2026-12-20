# Changelog

Versions follow [Semantic Versioning](https://semver.org/). MCP revision dates are independent of library versions. Expect API changes during the 0.x series. Pin a tag or commit in production builds.

## 0.1.0-alpha.1 — 2026-12-20

First public preview for MCP 2026-07-28.

- Added a pure Odin server registry, a stdio pump and an echo tool.
- Added client request and response helpers, retries, pagination, caching decisions, progress, logging and subscriptions.
- Added Streamable HTTP header and body handling, SSE event framing and OAuth metadata helpers for host applications.
- Generated structural checks for 155 definitions and tested 131 upstream examples, 155 generated examples and 400 rejection cases.
- Added 15 behavior tests, a subprocess integration test and three-platform CI.

This preview leaves network transport hosting, OAuth execution, concurrency and legacy interoperability to applications. See [coverage and limitations](COVERAGE.md).
