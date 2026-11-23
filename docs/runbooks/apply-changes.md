# Apply changes

Every `tofu apply` changes real GitHub settings. It needs the project owner's agreement in the session, given after the owner has read the reviewed plan. The agent guard asks on `tofu apply`; that prompt does not replace the owner's agreement. Only one person applies at a time: the lock object protects the state, but nothing coordinates two people who plan from different branches.

## Rules

- Apply one repository at a time with `-target`, starting with `ariadnev-feed-infra`. A rejected ruleset on the first repository (for example because the account is not on a plan that enforces rulesets on private repositories) stops the work before the other three are touched.
- Apply a saved plan file, never a bare `tofu apply`: what the owner read is exactly what runs.
- `-target` is not allowed together with a saved plan at apply time, so give the target to `plan` and apply the file.
- Never apply a plan that `tools/review-plan.sh` refuses.
- Keep `enforce_checks` at `false` until the check named `required` has run once in every repository. The change to `true` is a pull request to this repo, followed by a reviewed apply.

## Steps for one repository `<name>`

1. Plan only that repository and save the encrypted plan file. Plan files are ignored by git; never copy one into the repo or into a report.

   ```bash
   tofu -chdir=stacks/github plan -target='module.repository["<name>"]' -out="<name>.tfplan"
   ```

2. Review it. The script prints changed attributes by their full paths for updates and creates. It masks sensitive values and labels unknown values. It exits non-zero if the plan deletes or replaces a resource, creates a repository, changes `visibility`, `private` or `archived`, removes or weakens a ruleset's deletion, force-push, pull request or status check protections, grants bypass permissions, lowers active enforcement, or disables Actions SHA pinning. It also refuses unknown values in protected settings when it cannot verify their safety.

   ```bash
   tofu -chdir=stacks/github show -json "<name>.tfplan" | bash tools/review-plan.sh
   ```

3. Show the owner the target repository and the script output, including any changes to the ruleset's branch conditions. Wait for the owner's agreement for this exact repository.
4. Apply the file:

   ```bash
   tofu -chdir=stacks/github apply "<name>.tfplan"
   ```

5. Check what GitHub reports:

   ```bash
   gh repo view bavanchun/<name> --json defaultBranchRef,visibility
   gh api repos/bavanchun/<name>/rulesets --jq '.[].name'
   gh api repos/bavanchun/<name>/rules/branches/develop --jq '.[].type'
   ```

   The default branch is `develop`, the visibility is `PRIVATE`, both rulesets are listed, and the rules on `develop` include `non_fast_forward` and `deletion`.
6. Plan the same target again: it must report no changes.
7. If the apply stopped half way, follow the rollback runbook for that repository before touching the next one.

## After the last repository

Run a plan for the whole stack. It must report no changes. Delete the plan files:

```bash
tofu -chdir=stacks/github plan -detailed-exitcode
rm -f stacks/github/*.tfplan
```

Exit code 0 means no changes; 2 means there are changes to review.
