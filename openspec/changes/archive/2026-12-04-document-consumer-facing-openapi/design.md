# Design

## Context

See proposal.md (Why). `openapi/openapi.yaml` currently serves two readers: the openapi-generator `kotlin-spring` build, which turns it into the server interfaces and models the controllers implement, and API consumers. The generator runs with `interfaceOnly`, `documentationProvider: none` and `annotationLibrary: none`, so descriptions, examples, servers and security declarations are not expected to produce annotations or runtime behavior. Validation keywords (`minimum`, `minLength`, `pattern`, …) do: they become Bean Validation annotations on the generated interfaces.

The behavior being documented is already specified: API key auth, the 5-per-minute per-consumer rate limit with `hide_client_headers: true`, the 30-second proxy cache and the `Request-Id` correlation header in `openspec/specs/api-gateway/spec.md`; the gateway carve-out from the error envelope in `openspec/specs/api-error-responses/spec.md` ("Scope Is App-Originated Responses Only"); the zero-based pagination and out-of-range behavior in `openspec/specs/asset-management/spec.md`. In the containerized stack (`compose.app.yaml`) only Kong's port is published (`8080:8000`); `./gradlew bootRun` serves the app itself on 8080.

## Goals / Non-Goals

**Goals:**
- One contract that is correct for a consumer calling through the gateway, while generating exactly the same server behavior as today.
- Every documented gateway response shape is taken from a live response, not from Kong's documentation or memory.
- The documentation-only claim is verified mechanically (generated-code diff, existing tests, smoke test), not asserted.

**Non-Goals:**
- No new dependency (e.g. a JSON-Schema validator to check examples in tests) — see Risks for how examples are kept honest instead.
- No CI readiness gate (`postman spec ai-readiness --min-score`) in this change; the score is re-measured once and recorded. A gate can be proposed separately once a baseline exists.

## Decisions

### D1. One consumer-facing contract, not separate app and consumer specs
The single `openapi/openapi.yaml` documents the API as seen through the gateway; gateway-originated parts are labelled as such in their descriptions ("returned by the gateway; the request never reaches the app").
*Alternatives:* a second consumer spec, or an OpenAPI overlay applied on top of the app spec. Both keep the codegen input pristine but introduce a second artifact that can drift, which is the problem the spec-first workflow exists to prevent. Separate artifacts earn their cost when different teams own the app and the gateway; here one person owns both.

### D2. Gateway as the only server, with a path-less URL
`servers` lists the gateway's local address (`http://localhost:8080`, the `compose.app.yaml` mapping) with a description naming it as the Kong gateway. The URL carries no path, because the generator can derive a base path from the server URL; a path-less URL keeps request mappings unchanged. The `bootRun` exception goes in `info.description`, not as a second server, so tools that pick the first server never default to the unauthenticated app.

### D3. API key scheme declared per asset operation
A `components.securitySchemes` entry of type `apiKey`, `in: header`, named after the header Kong reads (`apikey` — Kong's default `key_names`, which `kong/kong.yml` does not override and `kong/test-gateway.sh` already sends), referenced from each `/assets` and `/assets/{id}` operation. `GET /health` declares `security: []`.
*Alternative:* a global `security` default with `/health` opting out. Rejected because Kong scopes `key-auth` to the asset route only; a global default would claim auth for any future path that the gateway does not actually protect. Per-operation mirrors where enforcement really is.

### D4. Gateway errors as shared response components with their own schema
`components.responses` gains `GatewayUnauthorized` (401) and `GatewayRateLimited` (429), referenced from every asset operation, both pointing at a new `GatewayError` schema that mirrors Kong's actual body. The schema's fields come from capturing real 401 and 429 bodies through the running stack (task 1.1), not from assumption.
*Alternative:* reuse `ErrorResponse`. Rejected — it would be false: Kong does not emit the platform envelope, and the local `api-error-responses` spec deliberately exempts gateway rejections. **Deviation called out:** the shared store's `api-error-responses` convention requires the envelope on every 4xx; this repo already deviates for gateway-originated responses (decided in `protect-asset-endpoints-with-api-key`), and this change documents that deviation rather than creating it. If Kong's body uses a non-camelCase field, the contract documents it as-is for the same reason (the gateway, not the app, owns that shape).

The 429 description carries the recovery rule: limit of 5 requests per minute per API key, no `Retry-After` or `RateLimit-*` headers (suppressed by `hide_client_headers`), wait for the next one-minute window.

### D5. Response headers as reusable header components
`components.headers` defines `Request-Id` and `X-Cache-Status`. `Request-Id` is referenced on every documented response of every operation (the gateway attaches it globally); `X-Cache-Status` on the 200 responses of `GET /assets` and `GET /assets/{id}`, whose descriptions also state the up-to-30-seconds staleness after a write. **Deviation called out:** `X-Cache-Status` breaks the store's `api-naming-conventions` header rule (no `X-` prefix); it is Kong's header name and renaming it is out of scope.

### D6. Descriptions and examples only — no new validation keywords
Parameters, properties and operations gain `description`s; request and response media types gain `example`s. No `pattern`, `format`, `maximum` or similar is added, even where it would be more precise (e.g. the 24-hex ObjectId form of `id`), because each such keyword changes generated Bean Validation and therefore app behavior. `id` is described as an opaque, server-assigned string. Error examples use codes and messages taken from the app's actual responses (`ApiErrorHandling.kt` and the existing tests), not invented ones.

### D7. Verification by generated-code diff
Before editing, snapshot `build/generated/openapi`; after editing, regenerate and diff. Accepted differences: comment/KDoc text, and one new, unused `GatewayError` model class. Any change to an annotation, signature, mapping path or validation constraint fails the change. Existing tests (`./gradlew build`) and the gateway smoke test must pass unchanged in behavior; the smoke test additionally gains assertions that 401 and 429 bodies carry the fields `GatewayError` requires, which turns the "documented body matches reality" scenarios into a CI check.

## Risks / Trade-offs

- [Documented gateway behavior drifts from `kong/kong.yml` (e.g. the limit or TTL changes)] → The `api-gateway` spec stays authoritative for behavior; descriptions name the values, and `CODING_STANDARDS.md`'s gateway section already requires gateway changes to update coverage — the smoke-test body assertions catch shape drift, and a reviewer of any Kong change checks `openapi.yaml` text.
- [Examples go stale or invalid without a schema validator in the build] → Examples are copied from real responses captured during implementation; the generated-code diff and Postman readiness re-run are reviewed; validating examples mechanically is left for a separate proposal if it proves to be a problem.
- [Kong upgrade changes its error body] → The smoke-test assertions on 401/429 bodies fail in CI on the image bump, pointing at the contract.
- [Header name `apikey` relies on Kong's default] → Documented explicitly in D3; if `key_names` is ever set in `kong/kong.yml`, the contract must change with it (the smoke test sends the header and would fail first).

## Migration Plan

Documentation-only: no deployment steps. Rollback is reverting `openapi/openapi.yaml` and the smoke-test assertions.

## Open Questions

- Exact fields of Kong's 401/429 bodies (e.g. whether a request id is included) — resolved by the live capture in task 1.1; it shapes `GatewayError`'s properties, not the approach.
