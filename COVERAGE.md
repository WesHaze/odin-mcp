# MCP 2026-07-28 coverage

The [specification](https://modelcontextprotocol.io/specification/2026-07-28) contains requirements beyond JSON Schema. Passing the suite does not establish full conformance.

## What runs in CI

[The fixture runner](scripts/test.mjs) loads the pinned upstream example files, generates one minimal value per definition, removes required fields individually and substitutes arrays for objects. The Odin reader checks 686 cases against the generated functions. The upstream examples are normalized through JSON parsing. The suite also starts an echo subprocess and checks discovery, listing, parse-error recovery, a notification with no reply and a multi-buffer Unicode tool call.

[The HTTP suite](scripts/http-test.mjs) starts the native server on an OS-assigned loopback port, sends requests over TCP and checks discovery, concurrent echo requests, header validation, method and path rejection, malformed JSON and a finite chunked SSE subscription. CI runs the HTTP suite with the pinned nightly and the other tests with both compilers.

The [protocol](tests/protocol_test.odin), [behavior](tests/behavior_test.odin) and [registry](tests/registry_test.odin) suites exercise the following areas.

| Area | Tested behavior | Boundary |
| --- | --- | --- |
| Base, versioning, discovery | JSON-RPC errors, IDs, malformed JSON, metadata, discovery and unsupported versions | Host enforces outstanding ID uniqueness. No legacy handshake or version fallback. |
| Tools | Listing, invocation, escaped and large inputs, input requests | Handler validates application schemas, permissions and output constraints. |
| Resources and templates | Lists, exact and template reads, missing resource error | Host resolves URI templates and enforces access. |
| Prompts and completion | List, get, completion and 100-value limit | Application supplies prompt and completion logic. |
| Pagination, caching | Opaque cursor propagation, TTL, scope isolation and retry exclusions | Single-page registry. Host owns cache keys, invalidation and storage. |
| Logging and progress | Level filtering, increasing progress and stop condition | Host schedules emissions, tracks tokens and manages rate limits. |
| Cancellation and subscriptions | Callback, acknowledgement ordering, correlation, event filtering and termination | Host owns active requests, stream lifetime and race handling. Blocking stdio cannot interrupt an executing handler. |
| Multi-round trips | Missing capabilities, roots retry, distinct IDs and opaque state | Host verifies state integrity and protects against replay. |
| Roots, sampling and elicitation | Request shapes, all upstream fixtures, roots answer matching | No model calls, filesystem discovery or consent UI. |
| Stdio | Real process, multiple frames, large Unicode message, error recovery | Sequential server. Client supplies its own process manager. |
| Streamable HTTP | Origin rejection, mirrored headers, Base64 names, parameter constraints, SSE events and comments | Native server handles loopback sockets and POST routing. The application manages TLS, authorization, long-lived stream cancellation and client-side SSE chunk assembly. |
| Authorization, discovery, registration and security | Metadata URL ordering, issuer matching, S256 advertisement and registration selection | No OAuth flow, token validation, redirect or network security tests. |

## Remaining verification

The generated validators check structure, constants, alternatives, required fields, item limits and numeric bounds used by the pinned schema. Format annotations are advisory. Integer checks use Odin i64 tokens. The generator is specific to this revision and is not a general JSON Schema engine.

Before claiming full interoperability, test against independent MCP implementations, including an authenticated HTTP deployment. Exercise streaming disconnects, concurrent requests, invalid credentials, token refresh, malicious discovery URLs, subscription recovery and host-enforced resource limits. These scenarios remain outside the preview suite.
