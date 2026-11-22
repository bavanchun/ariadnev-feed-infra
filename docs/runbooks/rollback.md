# Roll back

Use this when an apply stopped half way, or when a ruleset blocks work that must go on. Rollback is also an apply: it needs the project owner's agreement after the owner has read the plan. A rollback never deletes, archives or hides a repository.

## Order

For one repository, undo in this order so that nothing the next step needs is still blocked:

1. Remove the rulesets, so pushes and merges are possible again.
2. Return the default branch.
3. Bring the state back in line with GitHub and with the configuration.

## 1. Remove the rulesets

`tools/review-plan.sh` refuses every deletion by design, so this plan is read by hand. The only deletions allowed here are the two ruleset resources of one repository.

```bash
tofu -chdir=stacks/github plan -destroy \
  -target='module.repository["<name>"].github_repository_ruleset.develop' \
  -target='module.repository["<name>"].github_repository_ruleset.main' \
  -out="<name>-rollback.tfplan"
tofu -chdir=stacks/github show "<name>-rollback.tfplan"
```

Show the owner the plan. It must list exactly those two deletions and nothing else. After the owner agrees, apply the file and check `gh api repos/bavanchun/<name>/rulesets` returns an empty list.

If a ruleset blocks a fix and removal is too much, set the ruleset's `enforcement` to `disabled` in the GitHub settings page as an emergency measure, then restore the configuration through a pull request. Record that you did so.

## 2. Return the default branch

Set `default_branch = "main"` for that repository in `stacks/github/main.tf` through a pull request, then apply it as an in-place change using the apply runbook. Do not use `gh repo edit` for this: it would leave the state and the configuration disagreeing.

## 3. Reconcile

- Plan the repository again. Decide whether the configuration or GitHub is right, and change the configuration through a pull request until the plan shows no changes.
- If the state itself is damaged, remove only the damaged addresses with `tofu state rm '<address>'` and import them again as in the import runbook. `state rm` never touches GitHub.
- If the state is lost, import all four repositories again and plan. Nothing on GitHub needs to change for that.

## What never to do

- `tofu destroy` without `-target`.
- Deleting a repository or changing its visibility to repair a ruleset problem.
- Editing the state object in the bucket by hand.
