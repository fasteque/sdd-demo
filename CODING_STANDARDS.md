# Coding Standards

Rules code in this repository follows. Each one names a defect class that has actually occurred here
(a fixed review finding, a fix commit, or a `docs/solutions/` record) and that no build, test or CI
check catches on its own. Authors avoid these while writing; reviewers check every diff against them.
Where a solution record owns the detail, the rule links it.

## OpenAPI contract and generated code

`openapi/openapi.yaml` is the wire contract; server interfaces and models are generated from it.
Detail: `docs/solutions/tooling-decisions/openapi-spec-first-codegen-gotchas.md`.

- **Optional properties a client may send as `null` are `nullable: true`.** Without it the generator
  emits `@JsonSetter(nulls = Nulls.FAIL)` and a previously accepted explicit `null` becomes a 400.
  This includes fields the server itself emits as `null` (e.g. `Error.details`).
- **Constraints on array items need a hand-written check and a test.** `items:` constraints
  (`minLength`, `pattern`) on a `List<String>` are not enforced by the generated code as configured
  here, so declaring them in the schema alone validates nothing.
- **OAS `pattern`s are anchored (`^…$`).** JSON Schema `pattern` is a substring search while Bean
  Validation `@Pattern` matches the whole string; an unanchored pattern means different things to
  clients and to the server once generated constraints are enforced.
- **No hand-written validation that duplicates a generated constraint.** The generated interface's
  `@Valid`/`@Size`/`@Min` already reject the request before the controller runs, so a repeated check is
  unreachable dead code. Keep a hand-written check only for what the generator does not enforce.
- **The implementing controller carries its own `@RestController`,** even though the generated
  interface has one: component scanning only sees annotations declared on the class itself.
- **Every generated operation is overridden and covered by a test.** A missed override falls back to
  the interface's default and silently answers 501.
- **A domain class whose name collides with a generated model is imported with an alias,** so it is
  always clear which side of the persistence/wire boundary a type belongs to.

## Error responses

Every 4xx/5xx returns the platform envelope (`error.code`, `message`, `traceId`, `details`) built in
`ApiErrorHandling.kt`. Detail: `docs/solutions/tooling-decisions/spring-controller-advice-precedence-and-exception-mapping.md`.

- **No error path falls through to Spring's default error body.** A newly reachable exception type
  gets its own status-preserving handler ahead of the `Exception` catch-all; the catch-all is for
  genuinely unexpected errors only and maps to `INTERNAL_ERROR` 500.
- **The advice stays resource-agnostic.** Resource-specific codes (e.g. a not-found code) are chosen
  where the exception is thrown (`ResourceNotFoundException`), never hardcoded in the advice.
- **Raw exception messages never reach the client.** `message` is written for the client; framework
  or exception text can leak internals.
- **Validation `details` are deterministic and correctly addressed:** stable ordering, and field
  paths that name the actual element (including array indices).
- **The hand-written advice keeps a higher-precedence `@Order`** than the generator's own
  `@ControllerAdvice`, which claims overlapping exception types with no order of its own.
- **Every handler branch has a test,** asserting status, `error.code` and envelope shape. Which
  exception a validation path actually throws differs from what framework-version assumptions predict,
  so an untested branch is an unverified one.

## Persistence and configuration

- **Paginated queries specify an explicit sort,** so pages are deterministic across requests.
- **Configuration keys that a framework upgrade could rename are guarded by a test.** Spring Boot
  renamed `spring.data.mongodb.*` to `spring.mongodb.*`; the old key silently stopped binding and the
  app fell back to a default connection instead of failing.

## Kong gateway (`kong/`, `compose.app.yaml`)

- **Gateway plugins do not alter upstream responses** beyond what the `api-gateway` spec allows —
  check plugin defaults that inject headers (rate limiting adds `RateLimit-*` unless hidden).
- **Credentials are accepted only via header,** never via query string (which ends up in logs).
- **Startup fails fast when a required secret is unset or empty,** and any value substituted into
  configuration text is escaped for the substitution tool.
- **Caching never bypasses authentication, and writes are never cached.**
- **A change to gateway behavior gets coverage in `kong/test-gateway.sh`.**

## Specs and dependency bumps

- **`tasks.md` boxes are checked for every implemented task** in the same change.
- **An image tag that appears in several compose files moves in all of them together** (`mongo` lives
  in `compose.yaml`, `compose.app.yaml` and `compose.test.yaml`; a missed `compose.test.yaml` means the
  tests silently keep running the old version). See
  `docs/solutions/workflow-issues/verifying-dependency-bumps.md`.

## Maintaining this file

A rule belongs here only when its defect class showed up in a review finding the author fixed, a fix
commit, a cleanup that removed it across the codebase, or a `docs/solutions/` record — and no
compiler, test or CI check already catches it. State it as a condition that stays true without volatile
numbers or symbol names, group it by area, and link the solution record when one owns the detail.
Retire a rule when a check starts enforcing it or the code it guarded is gone.
