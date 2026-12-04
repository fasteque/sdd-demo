# Tasks

Group 1 captures the baseline (generated code and live gateway responses) before the contract is touched, because the
diff in 2.3 and the gateway schema in 2.1 depend on it. Groups 2–3 then follow the OAS-first order: edit
`openapi/openapi.yaml`, regenerate, and confirm no controller change is needed.

## 1. Baseline

- [x] 1.1 With Docker Desktop running (start it if `docker info` fails) and `.env` present, start `docker compose -f compose.app.yaml up --build --detach` and capture through the gateway (port 8080): a 401 body and headers (no `apikey` header), a 429 body and headers (6th asset request within a minute), a 200 `GET /assets` with `X-Cache-Status` and `Request-Id`, a 201 `POST /assets`, a 200 `GET /assets/{id}`, a 204 `DELETE`, a 404, and a 400 validation error; save them under the scratchpad (not the repo) and verify each file contains the status line, headers and body
- [x] 1.2 Run `./gradlew openApiGenerate` on the unchanged spec and copy `build/generated/openapi` to a scratchpad snapshot; verify the snapshot contains `AssetsApi.kt`, `HealthApi.kt` and the seven model files
- [x] 1.3 Run `postman spec ai-readiness openapi/openapi.yaml --output json` and keep the result as the before-score; verify it reports 80 / Excellent / medium confidence (or record the actual values if they differ)

## 2. Contract (`openapi/openapi.yaml`)

- [x] 2.1 Add the gateway as the only server (path-less URL) and extend `info.description` with the gateway framing, the `bootRun` exception and the `Request-Id` header (design D2, D5); add the `apiKey` security scheme and reference it from the four asset operations, with `security: []` on `GET /health` (D3); add the `GatewayError` schema with exactly the fields observed in 1.1 and the `GatewayUnauthorized` / `GatewayRateLimited` response components, referenced from every asset operation, the 429 description carrying the limit and the recovery rule — Kong counts per clock minute, so the limit resets at the start of the next minute, at most 60 seconds away (D4); verify `./gradlew openApiGenerate` succeeds
- [x] 2.2 Add descriptions to every parameter, operation and schema property (`page` zero-based default 0, `size` default 20 minimum 1, `id` opaque server-assigned string, pagination contract and out-of-range behavior on `GET /assets`, cache staleness on the two read operations), the `Request-Id` / `X-Cache-Status` header components, and an `example` on every request body and response body using the captures from 1.1 (D5, D6); add no validation keywords; verify with a throwaway scratchpad script (Python `yaml` + `jsonschema`, already installed locally — not a repo dependency) that every `parameters` entry has a `description`, every `content` media type has an `example`, and each example validates against its schema with `$ref`s resolved and `nullable` honored
- [x] 2.3 Regenerate with `./gradlew openApiGenerate` and diff `build/generated/openapi` against the 1.2 snapshot; verify the only differences are comment text and the new, unused `GatewayError` model — any annotation, signature, mapping-path or validation change means reverting the offending spec edit
- [x] 2.4 Confirm no controller change is required (the generated interfaces are unchanged per 2.3) and run `./gradlew build`; verify all existing tests pass with no test modified

## 3. Gateway smoke test

- [x] 3.1 Extend `kong/test-gateway.sh` so the existing 401 and 429 checks also assert the response body carries the field(s) `GatewayError` marks required (e.g. a non-empty `message`), keeping the script's existing helper style; verify `bash kong/test-gateway.sh` passes against the running stack (run it in a later clock minute than the 1.1 capture, whose 429 used up that minute's allowance) and fails if the asserted field name is temporarily changed in the script

## 4. Integration checks

- [x] 4.1 Re-run `postman spec ai-readiness openapi/openapi.yaml --output json`; verify authentication is detected, the 401/429 responses are counted, parameter documentation coverage is 100%, and examples are present, and record the before/after score, bucket and confidence in the change's commit message
- [x] 4.2 Run `openspec validate --all --strict` and verify it passes

## Workflow follow-up

- `/ce-code-review`, `/ce-compound`, `/openspec-sync-specs`, `/openspec-archive-change`, then one commit (implementation, learnings, synced spec, archived change) — per AGENTS.md Tier 2.
