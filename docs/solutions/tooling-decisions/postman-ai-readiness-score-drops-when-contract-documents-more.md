---
title: The Postman AI-readiness score can drop when the contract documents more
date: 2026-12-04
category: docs/solutions/tooling-decisions
module: "API contract (openapi/openapi.yaml) scored with `postman spec ai-readiness`"
problem_type: tooling_decision
component: tooling
severity: low
applies_when:
  - "Scoring openapi/openapi.yaml with `postman spec ai-readiness` before and after a contract change"
  - "Choosing a `--min-score` threshold for a CI readiness gate"
  - "Documenting auth, error responses, rate limiting or examples that were previously missing from the spec"
tags: [postman, ai-readiness, openapi, api-contract, ci-gate, scoring]
related_components: [api_layer, development_workflow]
retire_when: "Postman changes how `postman spec ai-readiness` derives the readiness score from complexity; check the CLI release notes, or re-score openapi/openapi.yaml and compare the JSON fields below"
---

# The Postman AI-readiness score can drop when the contract documents more

## Context

The `document-consumer-facing-openapi` change made `openapi/openapi.yaml` describe the API as reached through the Kong gateway. It added the API-key scheme, the gateway's 401 and 429 responses, descriptions for every parameter and examples for every body. The change was motivated by a readiness scan that found exactly those gaps, so the natural expectation was that the score would go up.

It went down. Measured with Postman CLI 1.73.0 (`postman spec ai-readiness openapi/openapi.yaml --output json`):

| Field | Before | After |
|---|---|---|
| `readiness.score_0_100` / bucket | 80 / Excellent | 65 / Good |
| `confidence` | medium | high |
| `docCoverage.evidence.params_documented_ratio` | 0 | 1 |
| `complexity.rcs` / `adjustment` / `ecs` | 4 / 0 / 4 | 8 / -1 / 7 |
| `complexity.score_0_10` / bucket | 2 / Simple | 3.5 / Moderate |
| Signals measured as `unknown` | 2 (`avg_response_size_kb`, `rate_limiting`) | 0 |

## Guidance

Read the readiness score as "how simple does this API look", not "how well is it documented". In both runs the score was exactly `100 - 10 × complexity.score_0_10`, and `score_0_10` was half of `ecs`, the raw complexity (`rcs`) plus the documentation-coverage adjustment. Each signal the spec newly *reveals* adds complexity points:

- declaring `securitySchemes` turned `auth_required` from `no` (0 points) to `optional` (1 point);
- documenting 401 and 429 moved `error_surface` and `error_codes_count` into higher buckets (1 point each);
- documenting the 429 turned `rate_limiting` from `unknown` (0 points) into `http-429` (1 point).

Full documentation coverage earned a -1 adjustment, which only partly offsets those four points. An `unknown` signal scores 0 points, so a spec that hides its auth, errors and rate limits looks *simpler* and scores *higher*.

The quality of documentation shows up in other fields. Judge a contract change by them:

- `confidence`: whether the signals could be measured at all. It rose from medium to high.
- `docCoverage`: parameter and operation description ratios.
- the signals that moved from `unknown` to measured.

## Why This Matters

Two wrong conclusions follow from reading the score alone. One is to treat the drop as a regression and remove the auth or error documentation to "fix" it, which brings back exactly what an agent needs to call the API and recover from failures. The other is to set a CI `--min-score` gate from the pre-change baseline (80 here): the honest contract would then fail its own gate. A threshold should come from a baseline taken *after* the contract states its real auth, errors and limits.

## When to Apply

Use this whenever a readiness score is compared across a contract change, or a gate threshold is being picked. It doesn't apply to changes that only add descriptions or examples to signals already measured. Those can only raise `docCoverage` and its adjustment, so the score shouldn't fall.

## Examples

A good before/after record of a readiness re-run, as in this change's commit message: "80 Excellent / medium confidence → 65 Good / high confidence; parameter docs 0% → 100%; unknown signals 2 → 0. The drop comes from complexity the spec now reveals (auth, 401/429, rate limit), not from worse documentation."

One quirk seen in the same run: `examples` were clearly read (`avg_response_size_kb` cites "16 documented example(s) sampled"), but the CLI's summary counter for total examples still reported 0. Use the signal evidence, not that counter, to check that examples were picked up.
