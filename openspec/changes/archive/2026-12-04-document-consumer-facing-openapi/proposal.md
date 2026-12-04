## Why

`openapi/openapi.yaml` describes the app as if clients called it directly, but every real consumer reaches it through the Kong gateway, which requires an API key on the asset routes, rate-limits them, and caches reads. A client — human or AI agent — following today's contract sends no key, gets a 401 it was never told about, and has no guidance when it hits a 429 or reads a stale list right after a write. A Postman AI-readiness scan (2026-12-04) scored the contract 80/100 ("Excellent") but only at medium confidence, and measured the gaps directly: no authentication documented, only 400/404 errors documented, 0% of parameters described, and no examples.

## What Changes

- The contract describes the API **as consumers reach it — through the gateway**: the gateway is the documented server, and the description notes that local `./gradlew bootRun` exposes the app without the gateway (no key, no rate limit, no cache).
- Document the **API key** the asset operations require (sent in a request header; `/health` stays open).
- Document the **gateway's own error responses** on the asset operations — 401 (missing/invalid key) and 429 (rate limit exceeded) — with the body shape Kong actually returns (not the platform error envelope, which by spec covers only app-originated errors), plus recovery guidance: on 429 there is no `Retry-After` header, so wait for the next one-minute window.
- Document **gateway behavior visible on responses**: cached asset reads (`X-Cache-Status`, and that a read up to 30 seconds after a write may not reflect it) and the `Request-Id` correlation header.
- **Describe every parameter** (`page` is zero-based, `size` defaults to 20, `id` is a server-assigned opaque string) and the pagination contract (how to tell the last page).
- Add **examples** for request bodies and for success and error responses.
- None of this changes how the app behaves: request validation, status codes and response bodies stay exactly as they are.

## Non-goals

- No change to the app's or the gateway's behavior — documentation of existing behavior only.
- No alignment with the shared store's `api-pagination` convention (1-based `page`, `pageSize`, `data`/`pagination` body) — the contract documents today's zero-based, flat `AssetPage` shape; adopting the convention would be a separate, breaking change.
- No rewriting of Kong's 401/429 bodies into the platform error envelope.
- No upper bound on `size` (an accepted, recorded trade-off — see `docs/residual-review-findings/c158db1.md`).
- No documentation of gateway responses outside the asset operations (e.g. Kong's 404 for an unrouted path).
- No published documentation site or Postman collection — the YAML file stays the single artifact.

## Capabilities

### New Capabilities
- `api-contract`: what the published OpenAPI contract tells consumers — that it describes the API as reached through the gateway, its authentication, gateway-originated errors and response headers, parameter meanings, and examples.

### Modified Capabilities
(none — the behavior being documented is already specified in `api-gateway`, `asset-management`, `api-error-responses` and `health-check`, and does not change)

## Impact

- `openapi/openapi.yaml`: servers, security scheme, gateway error responses and their schema, response headers, descriptions and examples.
- Generated code under `build/generated/openapi` (gitignored): expected to differ only in comments plus one new, unused model class for the gateway error body; verified by diffing before and after.
- No Kotlin, Kong, or compose changes; existing tests and the gateway smoke test must pass unchanged.
- AI-readiness score re-measured after the change to show which gaps closed.
