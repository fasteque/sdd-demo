# Review Policy

@CODING_STANDARDS.md

This file holds this repository's code-review policy; the rules code must follow are in
`CODING_STANDARDS.md`, included above.

## Don't re-flag accepted residuals

Findings the user accepted rather than fixed are recorded in `docs/residual-review-findings/<commit-sha>.md`,
each with its reason. Don't raise them again unless the change in review alters the reasoning recorded
there (for example, it adds a second paginated endpoint) — and then say what changed.

## Evidence a finding needs

A finding that rests on how the framework or generator behaves — which exception a request actually
raises, whether a check is reachable, what the generated code enforces — needs a test, a reproduction,
or a look at the generated source under `build/generated/openapi`, not a version-based assumption.
In this repository such assumptions have been wrong more than once.
