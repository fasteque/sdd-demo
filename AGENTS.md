# Project Conventions for AI-Assisted Development

This file is the canonical agent guide for this repo (Claude Code reads it via `CLAUDE.md`).
Tech stack, API/error/testing conventions and the approved-dependency list are in
[`docs/tech-stack.md`](docs/tech-stack.md) — **read it before writing code or specs.**

- [`CODING_STANDARDS.md`](CODING_STANDARDS.md) — the defect classes code here must avoid (OpenAPI
  codegen, error envelope, gateway, …). Read it before writing or reviewing code; update it when a
  change establishes or retires a rule.
- [`REVIEW.md`](REVIEW.md) — how code review behaves here (accepted residuals, evidence a finding
  needs). Read it before reviewing; update it when review policy changes.

Workflow steps below are written as `/skill-name`: they are skills (OpenSpec skills
installed globally via `openspec init --scope global`, Compound Engineering `ce-*` skills
from its plugin). Agents without slash commands should load the skill of the same name.

## Verify your work

MongoDB is started and stopped automatically by `spring-boot-docker-compose` —
from `compose.yaml` for `bootRun`, and from the separate, volume-less `compose.test.yaml`
for the test JVM (so tests never wipe dev data). **Docker must be running.**

| Check                                 | Command                    |
|---------------------------------------|----------------------------|
| Compile + all tests (what CI runs)    | `./gradlew build`          |
| Tests only                            | `./gradlew test`           |
| Regenerate OpenAPI interfaces/models  | `./gradlew openApiGenerate` (also runs before every compile) |
| Spec validation (what CI runs)        | `openspec validate --all --strict` |
| Shared platform conventions           | `openspec context`         |
| Run the app                           | `./gradlew bootRun` (http://localhost:8080) |
| Gateway smoke test (what CI runs)     | `bash kong/test-gateway.sh` against `docker compose -f compose.app.yaml up --build` (needs `.env`; see README) |

CI (`.github/workflows/ci.yml`) runs the build, spec validation and the gateway smoke test on
every push to `main`. Don't consider work done until the build and spec validation pass locally;
also run the gateway smoke test when touching `kong/`, `compose.app.yaml` or the `Dockerfile`.

## Spec ownership

**OpenSpec** is the single source of truth for feature specs. All feature work starts
with `/openspec-propose`, producing `openspec/changes/<change-name>/` with
`proposal.md`, `design.md`, `tasks.md` and delta `specs/`.

Behavior-neutral editorial fixes to a main spec (e.g. splitting an over-long requirement) may be
made directly — see "Main Spec" in `docs/CONCEPTS.md`.

Compound Engineering's `/ce-plan` and `/ce-work` MUST read from that path. Don't create a
separate brainstorm/plan document for a feature that already has an OpenSpec change
folder — `tasks.md` is the plan.

## Tiers

**Identify the tier before doing anything else.**

| Tier                                                | When                                           |
|-----------------------------------------------------|------------------------------------------------|
| **Tier 1 — Hotfix**                                 | Bug, typo, config change with obvious scope    |
| **Tier 2 — Standard Feature** *(project's default)* | Clear requirements, fits a normal work session |
| **Tier 3 — Major Feature**                          | Architecture change, multi-repo/service, or unclear scope |

**Escalation rule:** if scope grows mid-execution beyond the current tier, stop, re-tier,
and restart under the correct process rather than continuing under the wrong one.

### Tier 1 — Hotfix

No OpenSpec artifacts — skip `/openspec-propose`.

**Exception:** for any change touching an HTTP endpoint's request/response shape (including
error responses), check `openspec context` / referenced stores for platform-wide conventions
before implementing. Skipping the reviewed plan does not mean skipping established shared
contracts.

1. Genuine bug: `/ce-debug` — investigates and fixes the root cause. Not a bug (typo, config
   tweak, dependency bump): edit directly.
2. Verify (see above).
3. `/ce-code-review` — required, even for a one-line change.
4. `/ce-compound` — optional; recommended if the root cause was non-obvious.
5. Commit and push manually.

**Dependabot pull requests** (`.github/dependabot.yml`): a grouped minor/patch update that passes
CI may be merged without `/ce-code-review`, unless it touches the OpenAPI Generator or Spring Boot
plugin. Every other Dependabot PR (majors, and any generator or Spring Boot update) is a normal
Tier 1 bump: follow `docs/solutions/workflow-issues/verifying-dependency-bumps.md`, run
`/ce-code-review`, then merge.

### Tier 2 — Standard Feature

1. *(optional)* `/openspec-explore` — think the idea through before proposing; creates no files.
2. `/openspec-propose "<feature description>"` — human reviews `proposal.md`, `design.md`,
   `tasks.md`, `specs/` before anything is built.
3. *(optional)* `/ce-brainstorm` — only if the approach is genuinely unclear.
4. `/ce-plan` — reads `openspec/changes/<change-name>/tasks.md`, confirms/refines the execution
   approach.
5. `/ce-work` — implements against that plan, checking off `tasks.md` (`[x]`) as it goes, and
   verifies (see above).
6. `/ce-code-review` — parallel specialist review of the implementation. Findings the user
   accepts rather than fixes are recorded in `docs/residual-review-findings/<commit-sha>.md` —
   check that folder before changing an area it names (and when planning), so an accepted
   trade-off isn't re-flagged or silently contradicted.
7. `/ce-compound` — capture what was learned in `docs/solutions/` (by category, YAML frontmatter:
   `module`, `tags`, `problem_type`) — relevant to check when implementing or debugging in a
   documented area — and keep `docs/CONCEPTS.md` (shared domain vocabulary) current, relevant
   when orienting to the codebase or discussing domain concepts.
8. `/openspec-sync-specs` — merge the delta spec into `openspec/specs/`.
9. `/openspec-archive-change` — file the change (confirms all tasks are checked).
10. Commit and push manually — one commit with the implementation, learnings, synced spec and
    archived change.

`/openspec-apply-change` is OpenSpec's own implementer; here `/ce-work` does that job, so use
it only to resume a change that `/ce-work` didn't drive.

### Tier 3 — Major Feature

1. `/ce-strategy` — create/update `STRATEGY.md` (problem, target persona, success metrics).
   Must be complete before any spec work begins.
2. `/ce-ideate` — explore and rank approaches when the right one isn't obvious yet.
3. Then follow Tier 2 exactly, adding a separate `/security-review` pass immediately after
   `/ce-code-review`.

## Framework boundaries

Each layer has exactly one owner — don't cross it.

| Layer                 | Owner             | Commands                                                       | Produces                                                         |
|-----------------------|-------------------|----------------------------------------------------------------|------------------------------------------------------------------|
| Spec artifacts        | OpenSpec          | `/openspec-propose`, `/openspec-update-change`, `/openspec-sync-specs`, `/openspec-archive-change` | `proposal.md`, `design.md`, `tasks.md`, delta specs, archived change |
| Execution planning    | CE                | `/ce-plan`                                                     | Refined execution plan (reads `tasks.md`, never replaces it)     |
| Implementation        | CE                | `/ce-work`                                                     | Code changes; marks tasks `[x]` in `tasks.md`                    |
| Code review           | CE                | `/ce-code-review`                                              | Review findings                                                  |
| Knowledge capture     | CE                | `/ce-compound`                                                 | `docs/solutions/`, `docs/CONCEPTS.md`                            |
| Wire contracts (HTTP) | OpenAPI Generator | `./gradlew openApiGenerate`                                    | Kotlin server interfaces + models in `build/generated/openapi` (gitignored) |

Never duplicate or shadow OpenSpec artifacts.

## Rules

- Never skip `/ce-code-review` (sole exception: the grouped Dependabot PRs described under Tier 1);
  never skip `/ce-compound` for feature work.
- `tasks.md` is the executable ground truth during execution.
- **Scope changes mid-execution:** revise the plan with `/openspec-update-change` (keeps
  `proposal.md`, `design.md`, `tasks.md` and specs coherent), then re-run `/ce-plan` before
  continuing — don't let `/ce-work` proceed against a stale plan.
- Write/update tests for changed behavior before considering work done.
- Prefer clarity to speed.
- HTTP endpoints are covered by `openapi/openapi.yaml`, which is authoritative: edit it first,
  run `./gradlew openApiGenerate`, then implement the generated interface. Never hand-declare
  request/response DTOs for them.
- New dependencies must be on the approved list in `docs/tech-stack.md`; anything else needs
  explicit confirmation, proposed with rationale in `design.md` first.
