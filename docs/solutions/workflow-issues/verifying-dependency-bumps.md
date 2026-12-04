---
title: Verifying a dependency or toolchain version bump in this repo
date: 2026-11-18
category: docs/solutions/workflow-issues
module: "build & local stack (build.gradle.kts plugins, Gradle wrapper, compose.yaml / compose.app.yaml / compose.test.yaml images)"
problem_type: workflow_issue
component: development_workflow
severity: medium
applies_when:
  - "Bumping any plugin version in build.gradle.kts (Spring Boot, Kotlin, org.openapi.generator, dependency-management) or the Gradle wrapper"
  - "Bumping the mongo or kong image tag in compose.yaml / compose.app.yaml / compose.test.yaml, especially across a major version"
  - "Reviewing a Dependabot pull request for a major update"
symptoms:
  - "A mongo bump that misses compose.test.yaml leaves the tests running on the old image, so a green build proves nothing about the new version"
  - "(before 8b980ea) ./gradlew build hung silently in the test phase for 10+ minutes when no MongoDB was listening on localhost:27017"
root_cause: incomplete_setup
resolution_type: dependency_update
tags: [dependency-update, gradle, mongodb, docker, openapi-generator, kong, test-setup, upgrade-verification]
related_components: [tooling, testing_framework, infrastructure]
---

# Verifying a dependency or toolchain version bump in this repo

## Context

A routine bump (Spring Boot 4.1.1 -> 4.1.2, Kotlin 2.4.20 -> 2.4.21, openapi-generator 7.25.0 -> 7.27.0, Gradle 9.7.1 -> 9.9.1, kong 3.9.3 -> 3.9.4, mongo 8.0 -> 9.0) turned up three things that the code doesn't make obvious.

1. **The tests' MongoDB comes from its own compose file, and its tag has to move with the others.** At the time of this bump the tests needed a hand-started MongoDB on `localhost:27017` and hung silently for 10+ minutes without one. Since commit 8b980ea that is fixed: `spring-boot-docker-compose` is `testAndDevelopmentOnly` in `build.gradle.kts`, and `src/test/resources/config/application.yaml` makes it start a throwaway MongoDB from `compose.test.yaml` (separate compose project, no volume) for the test JVM. Docker still has to be running. The catch is that the `mongo` image tag now lives in three files: `compose.yaml` (bootRun), `compose.app.yaml` (the containerized stack) and `compose.test.yaml` (tests). A bump that misses `compose.test.yaml` still builds green, because the tests quietly keep running against the old image.
2. **The openapi-generator version decides the shape of the controller contract.** The project relies on specific generated output (see the related docs). A green build shows only that the code compiles. It doesn't show that the generated interfaces and models are unchanged.
3. **The mongo image major version has to match the data already in its volumes.** Mongo opens a data directory only when that directory's `featureCompatibilityVersion` (FCV) is the previous major version or newer. The app stack keeps its data in the named volume `sdd-demo-app_mongodb-data`.

## Guidance

Work through these steps in order:

1. **Make sure Docker is running.** The tests start their own MongoDB from `compose.test.yaml`; nothing needs starting by hand.
2. **Get a green baseline on the current versions first**, so that a later failure is clearly caused by the bump:
   ```bash
   ./gradlew clean build
   cp -r build/generated/openapi <scratch>/gen-before   # snapshot before bumping the generator
   ```
3. **Apply the bumps.** A `mongo` bump changes the tag in all three compose files (`compose.yaml`, `compose.app.yaml`, `compose.test.yaml`). For the wrapper, use `./gradlew wrapper --gradle-version <x>` rather than editing `gradle-wrapper.properties` by hand. Library versions are managed by the Spring Boot BOM, so bumping the Boot plugin moves them too.
4. **Before a mongo major bump, check the FCV of each existing volume** by mounting it in the *old* image:
   ```bash
   docker run -d --rm --name fcvcheck -v sdd-demo-app_mongodb-data:/data/db mongo:<old-tag>
   docker exec fcvcheck mongosh --quiet --eval \
     'db.adminCommand({getParameter:1,featureCompatibilityVersion:1}).featureCompatibilityVersion'
   docker stop fcvcheck
   ```
   If the FCV equals the old major, the new image opens the volume. Mongo never raises the FCV by itself, so rolling back to the old image stays possible until someone runs `setFeatureCompatibilityVersion` by hand.
5. **Rebuild against the new versions**, with `--warning-mode all` so that deprecations show up, then diff the generated code. The tests pick up the new `mongo` tag from `compose.test.yaml`:
   ```bash
   ./gradlew clean build --warning-mode all
   diff -r <scratch>/gen-before build/generated/openapi
   ```
   Changes to version banners and doc comments are harmless. Changes to annotations (`@RestController`, `@JsonSetter`, validation annotations), property names or nullability need a careful read against the codegen-gotchas doc.
6. **Smoke-test the real stack**, with Kong in front:
   ```bash
   docker compose -f compose.app.yaml up -d --build
   bash kong/test-gateway.sh        # reads KONG_ASSET_API_KEY from .env, hits http://localhost:8080
   docker compose -f compose.app.yaml down   # no -v: keep the data volume
   ```
7. Then run the required Tier 1 `/ce-code-review`.

CI (`.github/workflows/ci.yml`) repeats steps 5 (build and tests, without the generated-code diff) and 6 on every push and pull request. `.github/dependabot.yml` opens monthly pull requests: grouped minor/patch updates may be merged once CI passes, while each major update, and every OpenAPI Generator or Spring Boot update (excluded from the group), gets its own pull request and goes through this procedure, especially the FCV check (step 4) and the generated-code diff (step 5), which CI does not do.

## Why This Matters

- If a `mongo` bump skips `compose.test.yaml`, the tests keep verifying the old image and the build stays green, so it proves nothing about the new version.
- If you skip step 2, a test that was already failing gets blamed on the upgrade.
- If you skip the generated-code diff, a generator change such as the `@RestController` on the generated interface, or `nulls = FAIL`, can change the wire contract while every test still passes. That happens wherever no test covers the changed behavior.
- If you skip the FCV check, a mongo major bump can leave the container unable to open an existing volume. Worse, an FCV that was raised carelessly removes the option to roll back.

## When to Apply

- For every plugin, wrapper or image bump done by hand, and for every Dependabot pull request outside the grouped minor/patch ones (majors, OpenAPI Generator, Spring Boot). The grouped ones rely on CI.
- If `./gradlew test` fails to start its MongoDB, check that Docker is running before anything else.

## Examples

In the 2026-11-18 bump, verified with the procedure above:

- Baseline on 4.1.1 / 2.4.20 / 7.25.0 / Gradle 9.7.1 against mongo 8.0: 24/24 tests green.
- After the bump, against mongo 9.0.8: 24/24 green. The only difference in `build/generated/openapi` was cosmetic (version banners, plus one KDoc `@param` that is now rendered with backticks instead of HTML entities).
- `sdd-demo-app_mongodb-data` was at FCV `8.0`, so mongo 9.0 opened it.
- `kong/test-gateway.sh` passed 24/24 on kong 3.9.4.
- Gradle 9.9.1 with `--warning-mode all` reports a `Configuration.setVisible(boolean)` deprecation, scheduled for removal in Gradle 11. A `--warning-mode fail --stacktrace` run traced it to `OpenApiGeneratorPlugin.apply` inside the openapi-generator plugin, not to this build script. Before moving to Gradle 11, re-check whether a newer generator plugin has fixed it.

## Related

- [openapi-spec-first-codegen-gotchas.md](../tooling-decisions/openapi-spec-first-codegen-gotchas.md): the generated-output behaviors that step 5's diff protects.
- [spring-controller-advice-precedence-and-exception-mapping.md](../tooling-decisions/spring-controller-advice-precedence-and-exception-mapping.md): the generator-emitted `DefaultExceptionHandler`, and exception types that can shift with a Spring Boot or generator bump.
- `docs/tech-stack.md`: the approved dependency list. A version bump adds no coordinates, so it never needs approval, but a bump that changes the Spring Boot minor version should update the stack line there.
