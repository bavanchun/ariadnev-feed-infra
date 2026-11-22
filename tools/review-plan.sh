#!/usr/bin/env bash
# Review an OpenTofu plan before anyone applies it.
#
# Usage:
#   tofu show -json <plan file> | tools/review-plan.sh
#   tools/review-plan.sh <plan json file>
#
# Exit codes:
#   0  the plan is safe to show the project owner; the changes to read are printed
#   1  the plan is refused; the reasons are printed
#   2  bad usage or unreadable input
#
# A plan is refused when it:
#   - deletes or replaces any resource;
#   - creates a repository;
#   - changes the visibility, privacy or archived flag of a repository.
# Removing a repository from the stack plans a delete, so it is refused as well. Everything else is
# printed as a list of changes for the owner to read before agreeing to an apply.
set -euo pipefail

if [ "$#" -gt 1 ]; then
  echo "usage: tofu show -json <plan file> | tools/review-plan.sh   (or pass the JSON file as the only argument)" >&2
  exit 2
fi
command -v jq >/dev/null || {
  echo "jq is required" >&2
  exit 2
}

if [ "$#" -eq 1 ] && [ "$1" != "-" ]; then
  [ -f "$1" ] || {
    echo "plan file not found: $1" >&2
    exit 2
  }
  plan_json=$(cat -- "$1")
else
  plan_json=$(cat)
fi

if ! printf '%s' "$plan_json" | jq -e 'type == "object" and has("format_version")' >/dev/null 2>&1; then
  echo "input is not the JSON that 'tofu show -json <plan file>' prints" >&2
  exit 2
fi

# Refusals, one per line.
refusals=$(
  printf '%s' "$plan_json" | jq -r '
    (.resource_changes // [])[]
    | . as $rc
    | ($rc.change.actions // []) as $actions
    | (
        if ($actions | index("delete")) != null then
          "\($rc.address): plan would delete or replace the resource (actions: \($actions | join(", ")))"
        else empty end
      ),
      (
        if $rc.type == "github_repository" and ($actions | index("create")) != null then
          "\($rc.address): plan would create a repository"
        else empty end
      ),
      (
        if $rc.type == "github_repository" and ($actions | index("update")) != null then
          ["visibility", "private", "archived"][] as $key
          | if ($rc.change.after_unknown[$key] // false) == true then
              "\($rc.address): \($key) becomes unknown, so it cannot be shown to stay the same"
            elif ($rc.change.before[$key]) != ($rc.change.after[$key]) then
              "\($rc.address): \($key) changes from \($rc.change.before[$key] | tojson) to \($rc.change.after[$key] | tojson)"
            else empty end
        else empty end
      )
  '
)

# Changes to read: every create or update with the attributes that differ. Sensitive values are masked.
changes=$(
  printf '%s' "$plan_json" | jq -r '
    def show($value; $sensitive):
      if $sensitive == true then "(sensitive)"
      else ($value | tojson | if length > 120 then .[0:117] + "..." else . end)
      end;
    (.resource_changes // [])[]
    | . as $rc
    | ($rc.change.actions // []) as $actions
    | select(($actions | index("no-op")) == null and ($actions | index("read")) == null)
    | "  \($actions | join("+")) \($rc.address)",
      (
        if ($actions == ["update"]) then
          ($rc.change.before // {}) as $before
          | ($rc.change.after // {}) as $after
          | ($rc.change.before_sensitive // {}) as $before_sensitive
          | ($rc.change.after_sensitive // {}) as $after_sensitive
          | ([$before, $after] | map(keys) | add | unique | map(select(. != "etag"))) [] as $key
          | select(($before[$key]) != ($after[$key]))
          | "      \($key): \(show($before[$key]; $before_sensitive[$key])) -> \(show($after[$key]; $after_sensitive[$key]))"
        else empty end
      )
  '
)

if [ -n "$refusals" ]; then
  echo "plan REFUSED:"
  printf '%s\n' "$refusals" | sed 's/^/  - /'
  if [ -n "$changes" ]; then
    echo
    echo "other changes in the same plan:"
    printf '%s\n' "$changes"
  fi
  exit 1
fi

if [ -z "$changes" ]; then
  echo "plan has no changes."
else
  echo "changes to read before agreeing to an apply:"
  printf '%s\n' "$changes"
fi
echo "plan accepted: no deletion, no repository creation, no visibility or archive change."
