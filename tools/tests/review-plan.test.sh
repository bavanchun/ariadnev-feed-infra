#!/usr/bin/env bash
# Tests for tools/review-plan.sh. Each fixture is a plan in the shape that
# `tofu show -json <plan file>` prints. Run from anywhere: bash tools/tests/review-plan.test.sh
set -uo pipefail

here=$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)
script="$here/../review-plan.sh"
fixtures="$here/fixtures"

failures=0
output=""
status=0

run() {
  output=$(bash "$script" "$@" 2>&1)
  status=$?
}

expect_status() {
  local name=$1 want=$2
  if [ "$status" -ne "$want" ]; then
    printf 'FAIL %s: exit %s, want %s\n%s\n' "$name" "$status" "$want" "$output" >&2
    failures=$((failures + 1))
  else
    printf 'ok   %s\n' "$name"
  fi
}

expect_text() {
  local name=$1 text=$2
  if ! printf '%s' "$output" | grep -qF -- "$text"; then
    printf 'FAIL %s: output lacks %s\n%s\n' "$name" "$text" "$output" >&2
    failures=$((failures + 1))
  fi
}

expect_no_text() {
  local name=$1 text=$2
  if printf '%s' "$output" | grep -qF -- "$text"; then
    printf 'FAIL %s: output must not contain %s\n%s\n' "$name" "$text" "$output" >&2
    failures=$((failures + 1))
  fi
}

run "$fixtures/no-changes.json"
expect_status "a plan without changes is accepted" 0
expect_text "a plan without changes is accepted" "plan has no changes"

run "$fixtures/in-place-changes.json"
expect_status "in-place updates and a new ruleset are accepted" 0
expect_text "in-place updates and a new ruleset are accepted" 'branch: "main" -> "develop"'
expect_text "in-place updates and a new ruleset are accepted" "create module.repository"
expect_no_text "in-place updates and a new ruleset are accepted" "etag"

run "$fixtures/visibility-becomes-public.json"
expect_status "a visibility change to public is refused" 1
expect_text "a visibility change to public is refused" 'visibility changes from "private" to "public"'

run "$fixtures/repository-archived.json"
expect_status "archiving a repository is refused" 1
expect_text "archiving a repository is refused" "archived changes from false to true"

run "$fixtures/visibility-unknown.json"
expect_status "an unknown visibility is refused" 1
expect_text "an unknown visibility is refused" "visibility becomes unknown"

run "$fixtures/ruleset-deleted.json"
expect_status "deleting any resource is refused" 1
expect_text "deleting any resource is refused" "would delete or replace"

run "$fixtures/repository-replaced.json"
expect_status "replacing a repository is refused" 1
expect_text "replacing a repository is refused" "delete, create"

run "$fixtures/repository-created.json"
expect_status "creating a repository is refused" 1
expect_text "creating a repository is refused" "would create a repository"

run "$fixtures/sensitive-change.json"
expect_status "a sensitive change is accepted" 0
expect_text "a sensitive change is accepted" "(sensitive)"
expect_no_text "a sensitive change is accepted" "must-not-print"

expect_refusal() {
  local fixture=$1 name=$2 reason=$3
  run "$fixtures/$fixture.json"
  expect_status "$name" 1
  expect_text "$name" "$reason"
}

expect_refusal ruleset-deletion-disabled "allowing branch deletion is refused" "weakens the deletion rule"
expect_refusal ruleset-force-push-unrestricted "allowing force pushes is refused" "weakens the non_fast_forward rule"
expect_refusal ruleset-pull-request-removed "removing the pull request rule is refused" "weakens the pull_request rule"
expect_refusal ruleset-status-checks-removed "removing the required checks rule is refused" "weakens the required_status_checks rule"
expect_text "removed status checks include their full leaf paths" \
  'rules[0].required_status_checks[0].required_check[0].context: "required" -> (absent)'
expect_refusal ruleset-enforcement-disabled "disabling enforcement is refused" "enforcement changes away from active"
expect_refusal ruleset-bypass-added "adding a bypass grant is refused" "adds a bypass actor or expands its bypass permissions"
expect_text "added bypass actors include their full leaf paths" 'bypass_actors[0].actor_type: (absent) -> "RepositoryRole"'
expect_refusal ruleset-pull-request-weakened "loosening pull request requirements is refused" "weakens the pull_request rule"
expect_refusal ruleset-status-checks-weakened "loosening existing status checks is refused" "weakens the required_status_checks rule"
expect_refusal ruleset-protection-unknown "unknown protection settings are refused" "pull_request rule becomes unknown"
expect_text "unknown values use their full leaf paths" 'rules[0].pull_request[0].allowed_merge_methods: ["merge"] -> (known after apply)'
expect_refusal actions-sha-pinning-disabled "disabling Actions SHA pinning is refused" "disables SHA pinning"

run "$fixtures/ruleset-strengthened.json"
expect_status "stronger rules remain allowed" 0
expect_text "changed branch refs are printed in full" \
  'conditions[0].ref_name[0].include[1]: (absent) -> "refs/heads/a-long-branch-name-for-the-review-output/with-several-segments-to-prove-the-complete-value-is-printed/through-the-very-last-character"'
expect_text "narrowed bypass mode is shown" 'bypass_actors[0].bypass_mode: "always" -> "pull_request"'
expect_text "increased pull request review count is shown" 'rules[0].pull_request[0].required_approving_review_count: 1 -> 2'

run "$fixtures/ruleset-created.json"
expect_status "creating an active ruleset without bypass actors is allowed" 0
expect_text "create shows nested rule values" 'rules[0].required_status_checks[0].required_check[0].context: (absent) -> "required"'
expect_text "create shows computed fields" 'ruleset_id: (absent) -> (known after apply)'

run "$fixtures/nested-sensitive-change.json"
expect_status "changing a nested sensitive value is accepted" 0
expect_text "visible nested siblings remain visible" 'values[0].visible: "before" -> "after"'
expect_text "a nested sensitive marker masks both sides" 'values[0].protected.value: (sensitive) -> (sensitive)'
expect_no_text "nested private values stay masked" 'nested-private-value'

printf '%s' "$(cat "$fixtures/visibility-becomes-public.json")" | bash "$script" >/dev/null 2>&1
status=$?
output="(read from standard input)"
expect_status "a plan on standard input is read" 1

printf 'not json' | bash "$script" >/dev/null 2>&1
status=$?
output="(not json on standard input)"
expect_status "input that is not a plan is a usage error" 2

run "$fixtures/does-not-exist.json"
expect_status "a missing file is a usage error" 2

if [ "$failures" -ne 0 ]; then
  printf '%s test(s) failed\n' "$failures" >&2
  exit 1
fi
echo "all review-plan tests passed"
