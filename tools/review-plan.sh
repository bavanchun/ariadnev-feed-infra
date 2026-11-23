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
#   - changes the visibility, privacy or archived flag of a repository;
#   - weakens ruleset protections, adds bypass permissions, or lowers active enforcement;
#   - disables Actions SHA pinning.
# The owner sees the changed attribute paths before agreeing to an apply.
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
    # A marker can cover an entire subtree or individually marked descendants.
    def marked($path):
      if . == true then true
      elif $path == [] then any(..; . == true)
      elif . == null or . == false then false
      else .[$path[0]] | marked($path[1:])
      end;

    def dropped_flags($before; $after; $flags):
      any($flags[]; . as $key | $before[$key] == true and $after[$key] != true);

    def weaker_pull_request($before; $after):
      $before != null and (
        $after == null
        or (($after.required_approving_review_count // 0) < ($before.required_approving_review_count // 0))
        or dropped_flags($before; $after; [
          "dismiss_stale_reviews_on_push", "require_code_owner_review",
          "require_last_push_approval", "required_review_thread_resolution"
        ])
        or (
          ["merge", "squash", "rebase"] as $defaults
          | (($after.allowed_merge_methods // $defaults) - ($before.allowed_merge_methods // $defaults)) != []
        )
        or any($before.required_reviewers[]?; . as $old
          | $old.minimum_approvals > 0 and all($after.required_reviewers[]?;
            .reviewer != $old.reviewer
            or .minimum_approvals < $old.minimum_approvals
            or ($old.file_patterns - .file_patterns) != []
          )
        )
      );

    def weaker_status_checks($before; $after):
      $before != null and (
        $after == null
        or dropped_flags($before; $after; ["strict_required_status_checks_policy"])
        or ($before.do_not_enforce_on_create != true and $after.do_not_enforce_on_create == true)
        or any($before.required_check[]?; . as $old
          | all($after.required_check[]?;
            .context != $old.context
            or (($old.integration_id // 0) != 0 and .integration_id != $old.integration_id)
          )
        )
      );

    def ruleset_refusals:
      . as $change
      | (.before.rules[0] // {}) as $before
      | (.after.rules[0] // {}) as $after
      | (
          if (.after_unknown | marked(["enforcement"])) then
            "ruleset enforcement becomes unknown"
          elif .before.enforcement == "active" and .after.enforcement != "active" then
            "ruleset enforcement changes away from active"
          else empty end
        ),
        (
          if (.after_unknown | marked(["bypass_actors"])) then
            "ruleset bypass actors become unknown"
          elif any(.after.bypass_actors[]?; . as $actor
            | all($change.before.bypass_actors[]?;
                .actor_type != $actor.actor_type
                or (.actor_id // 0) != ($actor.actor_id // 0)
                or (.bypass_mode != $actor.bypass_mode
                  and (.bypass_mode != "always" or $actor.bypass_mode != "pull_request"))
              )
          ) then
            "ruleset adds a bypass actor or expands its bypass permissions"
          else empty end
        ),
        (
          ["deletion", "non_fast_forward", "pull_request", "required_status_checks"][] as $rule
          | if (.after_unknown | marked(["rules", 0, $rule])) then
              "ruleset \($rule) rule becomes unknown"
            elif (if $rule == "pull_request" then
                weaker_pull_request($before[$rule][0]; $after[$rule][0])
              elif $rule == "required_status_checks" then
                weaker_status_checks($before[$rule][0]; $after[$rule][0])
              else dropped_flags($before; $after; [$rule]) end)
            then "ruleset weakens the \($rule) rule"
            else empty end
        );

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
          | if ($rc.change.after_unknown | marked([$key])) then
              "\($rc.address): \($key) becomes unknown, so it cannot be shown to stay the same"
            elif ($rc.change.before[$key]) != ($rc.change.after[$key]) then
              if ($rc.change.before_sensitive | marked([$key])) or ($rc.change.after_sensitive | marked([$key])) then
                "\($rc.address): \($key) changes (sensitive)"
              else
                "\($rc.address): \($key) changes from \($rc.change.before[$key] | tojson) to \($rc.change.after[$key] | tojson)"
              end
            else empty end
        else empty end
      ),
      (
        if $rc.type == "github_repository_ruleset" and ($actions | any(. == "create" or . == "update")) then
          $rc.change | ruleset_refusals | "\($rc.address): \(.)"
        else empty end
      ),
      (
        if $rc.type == "github_actions_repository_permissions"
          and ($actions | any(. == "create" or . == "update")) then
          $rc.change
          | if .before.sha_pinning_required == true and (.after_unknown | marked(["sha_pinning_required"])) then
              "\($rc.address): SHA pinning becomes unknown"
            elif .before.sha_pinning_required != false and .after.sha_pinning_required == false then
              "\($rc.address): disables SHA pinning"
            else empty end
        else empty end
      )
  '
)

# Changes to read: every create or update with the attributes that differ. Sensitive values are masked.
changes=$(
  printf '%s' "$plan_json" | jq -r '
    def container: type == "object" or type == "array";
    def fields: if container then keys[] else empty end;

    # A slot is empty when the path is absent and contains one value otherwise.
    # This keeps missing values distinct from JSON null and false.
    def slot($key):
      if (type == "object" and ($key | type) == "string")
        or (type == "array" and ($key | type) == "number") then
        if has($key) then [.[$key]] else [] end
      else [] end;

    def path_label:
      reduce .[] as $key ("";
        if ($key | type) == "number" then . + "[\($key)]"
        elif ($key | test("^[a-zA-Z_][a-zA-Z0-9_]*$")) then
          if . == "" then $key else . + "." + $key end
        else . + "[\($key | tojson)]" end
      );

    def show($value; $sensitive; $unknown):
      if $unknown == true then "(known after apply)"
      elif $value == [] then "(absent)"
      elif $sensitive then "(sensitive)"
      else $value[0] | tojson
      end;

    def line($path; $before; $after; $sensitive; $unknown):
      "      \($path | path_label): \(show($before; $sensitive; false)) -> \(show($after; $sensitive; $unknown))";

    def diff($path; $before; $after; $sensitive_before; $sensitive_after; $unknown):
      if $before == $after and ($unknown | any(..; . == true) | not) then empty
      elif $sensitive_before == true or $sensitive_after == true then
        line($path; $before; $after; true; $unknown)
      elif $unknown == true then
        line($path; $before; $after; ([$sensitive_before, $sensitive_after] | any(..; . == true)); true)
      else
        ([$before[0], $after[0], $unknown] | [ .[] | fields ] | unique
          | if $path == [] then map(select(. != "etag")) else . end) as $keys
        | if $keys == [] then
            if $path != [] then line($path; $before; $after; false; false) else empty end
          else
            (if $before != [] and ($before[0] | container | not) then
              line($path; $before; []; false; false) else empty end),
            (if $after != [] and ($after[0] | container | not) then
              line($path; []; $after; false; false) else empty end),
            ($keys[] as $key
              | diff(
                  $path + [$key];
                  ($before[0] | slot($key));
                  ($after[0] | slot($key));
                  ($sensitive_before | slot($key) | .[0]);
                  ($sensitive_after | slot($key) | .[0]);
                  ($unknown | slot($key) | .[0])
                ))
          end
      end;

    (.resource_changes // [])[]
    | . as $rc
    | ($rc.change.actions // []) as $actions
    | select(($actions | index("no-op")) == null and ($actions | index("read")) == null)
    | "  \($actions | join("+")) \($rc.address)",
      (
        if ($actions | any(. == "create" or . == "update")) then
          $rc.change
          | diff([]; [.before | objects]; [.after | objects]; .before_sensitive; .after_sensitive; .after_unknown)
        else empty end
      )
  '
)

if [ -n "$refusals" ]; then
  echo "plan REFUSED:"
  printf '%s\n' "$refusals" | sed 's/^/  - /'
  if [ -n "$changes" ]; then
    echo
    echo "changes in the refused plan:"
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
echo "plan accepted by the review guard."
