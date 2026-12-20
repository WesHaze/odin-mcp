# Contributing

Start with a small issue for API changes. Include the use case, affected MCP revision and a minimal example. For a bug fix, include a test that failed before the change.

## Local checks

Use the 2026-12-20 Odin nightly (or a compatible compiler with core:http/server) and Node.js 22 or later. Node runs the developer scripts with built-in modules only. It is not part of the library.

```sh
git clone --filter=blob:none --no-checkout https://github.com/modelcontextprotocol/modelcontextprotocol.git .spec
git -C .spec sparse-checkout set schema/2026-07-28
git -C .spec checkout --detach 4f01812225e7f3862d9ebf19de6b8e173e253102
node scripts/schema.mjs .spec
git diff --exit-code -- protocol/schema.odin
odin test tests -strict-style -vet
node scripts/test.mjs .spec
node scripts/http-test.mjs
```

CI also checks stdio and schema compatibility with dev-2026-12. The HTTP test binds to an ephemeral loopback port and stops its child process on exit. The test scripts compile the fixture reader and example into a temporary directory. They never download dependencies. The Odin unit tests run offline without the checkout.

## Style and ownership

Follow the [Odin collection conventions](https://forum.odin-lang.org/t/what-are-packages-and-collections/434) and the project editor settings. Use single-word package names, tabs, descriptive procedure names, explicit lifetimes and error returns. Preserve the caller's allocator and avoid global mutable state. New public procedures should document ownership and failure cases. Add tests for malformed inputs as well as a successful exchange.

Change the generator instead of editing `protocol/schema.odin` directly. For a protocol update, review the normative changes, pin the same upstream commit here and in CI, regenerate the checks and review the diff. Update the example count, coverage matrix and changelog together.

Keep pull requests focused and use synthetic, redacted data. Contributions must be compatible with the project's licensing. See [SECURITY.md](SECURITY.md) for private reporting.
