# Security

Report vulnerabilities privately through [GitHub Security Advisories](https://github.com/WesHaze/odin-mcp/security/advisories/new). Include the tag or commit, operating system, Odin version, impact and a minimal reproduction using synthetic inputs. Omit credentials, private prompts and user data.

During the preview period fixes target main and the most recent prerelease. No older line has a backport commitment.

## Deployment boundaries

- Treat all messages and metadata as untrusted. Client and server names are self-reported. Validate arguments and enforce authorization in handlers before any side effects.
- The example only echoes text. Keep stdio logs on stderr. The default pump caps input frames at 4 MiB and processes one at a time. Use host-level timeouts and memory limits.
- For HTTP, use an authenticated host, TLS, a strict Origin allowlist, duplicate-header rejection, size limits and request deadlines. Verify token audience and scope in the host. Never forward a received bearer token to another service.
- The authorization helpers operate on already validated components. Use a maintained OAuth implementation for PKCE, metadata retrieval, redirect checks, consent, token storage and rotation. Restrict outbound targets and redirects before following metadata URLs.
- Bind any stateful retries to the requesting principal and validate their integrity. Enforce one-time consumption where relevant. Require consent before exposing roots, sending data for sampling or following an elicitation URL.
- Schema validation checks message structure. It cannot authorize a tool call, validate application-specific schemas or enforce process isolation.
