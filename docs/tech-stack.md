# Tech Stack

Kotlin, Spring Boot 4.2, Spring Data MongoDB, Gradle
API conventions: RESTful endpoints, JSON request/response bodies
API contracts: HTTP endpoints are OpenAPI-spec-first. `openapi/openapi.yaml` is authoritative for wire contracts (request/response shapes, status codes) and currently covers all HTTP endpoints in this repo. Workflow: edit the spec first, run `./gradlew openApiGenerate` to regenerate server interfaces/models (output under `build/generated/openapi`, gitignored — never hand-edited or committed), then implement/update the controller against the generated interface. Don't hand-declare request/response DTOs for OAS-covered endpoints — implement the generated models instead. Codegen pitfalls (`@RestController` on the implementing class, `nullable: true`, array-item constraints, anchored patterns) are rules in `CODING_STANDARDS.md`.
Style: idiomatic Kotlin, constructor injection, no unnecessary abstractions
Testing: JUnit 5 + Spring Boot Test + MockMvc, tests co-located under src/test/kotlin mirroring main package structure
Error responses: every 4xx/5xx response returns the platform-standard envelope (see the `sdd-demo-api-contracts` store's `api-error-responses` spec) — a top-level `error` object with `code` (stable, SCREAMING_SNAKE_CASE), `message`, `traceId`, and `details` (array of `{field, code, message}`) for validation failures. Built via a single `@RestControllerAdvice` (`ApiErrorHandling.kt`): hand-thrown `ResourceNotFoundException` carries resource-specific not-found codes, `ResponseStatusException` any other hand-thrown status, `RequestValidationException` hand-written checks; framework exceptions each map to their own status, and a final `Exception` catch-all maps genuinely unexpected errors to `INTERNAL_ERROR` 500. `Error`/`ErrorDetail`/`ErrorResponse` are OAS-first generated models like everything else, declared in `openapi/openapi.yaml`. Handler rules (precedence `@Order`, no fall-through, no leaked messages, tests per branch) are in `CODING_STANDARDS.md`; the full exception mapping is in `ApiErrorHandling.kt` and `docs/solutions/tooling-decisions/spring-controller-advice-precedence-and-exception-mapping.md`.

This is a personal learning sandbox to experiment with spec-driven development — not a production system.

## Approved Dependencies

The following `groupId:artifactId` combinations are pre-approved and can be added without asking:

- `org.springframework.boot:spring-boot-starter-web`
- `org.springframework.boot:spring-boot-starter-webmvc`
- `org.springframework.boot:spring-boot-starter-validation`
- `org.springframework.boot:spring-boot-starter-data-mongodb`
- `org.springframework.boot:spring-boot-starter-test`
- `org.springframework.boot:spring-boot-starter-data-mongodb-test`
- `org.springframework.boot:spring-boot-starter-webmvc-test`
- `org.jetbrains.kotlin:kotlin-reflect`
- `tools.jackson.module:jackson-module-kotlin`
- `org.jetbrains.kotlin:kotlin-test-junit5`
- `org.junit.platform:junit-platform-launcher`
- `org.springframework.boot:spring-boot-docker-compose` (`testAndDevelopmentOnly` — auto-starts/stops services in `compose.yaml` for `bootRun`, and `compose.test.yaml` for the test JVM)

**Any dependency not on this list requires explicit confirmation before being added** — propose it in the change's `design.md` first (what it's for, why an existing approved dependency or plain Kotlin/JVM stdlib code can't do the job), and wait for approval before adding it to `build.gradle.kts`. This applies even for a single method's worth of functionality — prefer a few lines of hand-written code over a new dependency for narrow, one-off needs.
