#!/usr/bin/env bash
# PostToolUse hook: after an edit to a living spec (openspec/specs/), run
# `openspec validate --specs`. Silent on success; on failure, exit 2 so the agent
# sees the validation output and fixes it.
# Change folders (openspec/changes/) are deliberately not checked here: they are
# written file by file during /openspec-propose and are invalid until complete.
# CI validates everything with `openspec validate --all`.
input=$(cat)
printf '%s' "$input" | grep -Eq '"file_path" *: *"[^"]*openspec[\\/]+specs[\\/]' || exit 0

cd "${CLAUDE_PROJECT_DIR:-.}" || exit 0
command -v openspec >/dev/null 2>&1 || exit 0

if ! output=$(openspec validate --specs --no-interactive 2>&1); then
  printf 'openspec validate --specs failed after this edit:\n%s\n' "$output" >&2
  exit 2
fi
exit 0
