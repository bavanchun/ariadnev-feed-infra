# Import the existing repositories

The four repositories already exist and are private. They are only ever imported into the state: never created again, never deleted, never switched to another visibility. Import writes to the encrypted state and changes nothing on GitHub.

Run it once, after the state backend is initialised and `GITHUB_TOKEN` is in the vault. All commands run from the repository root with the credentials delivered to the one `tofu` process, as in the bootstrap runbook (`ak secrets run --env ... -- "$(command -v tofu)" ...`).

## Resources to import

For each repository `<name>` the stack has these resources. The import id is the bare repository name for all of them.

| Address (inside `module.repository["<name>"]`) | Import id |
|---|---|
| `github_repository.this` | `<name>` |
| `github_branch_default.this` | `<name>` |
| `github_actions_repository_permissions.this` | `<name>` |
| `github_workflow_repository_permissions.this` | `<name>` |
| `github_actions_repository_access_level.this[0]` (only `ariadnev-feed`) | `ariadnev-feed` |

The two rulesets do not exist yet. They are created by the first apply, one repository at a time.

## Commands

```bash
stack=stacks/github
for name in ariadnev-feed ariadnev-feed-backend ariadnev-feed-frontend ariadnev-feed-infra; do
  for resource in github_repository.this github_branch_default.this \
    github_actions_repository_permissions.this github_workflow_repository_permissions.this; do
    tofu -chdir="$stack" import "module.repository[\"$name\"].$resource" "$name"
  done
done
tofu -chdir="$stack" import 'module.repository["ariadnev-feed"].github_actions_repository_access_level.this[0]' ariadnev-feed
```

An `import` writes state, so the agent guard may ask. That is expected.

## Check the import

1. `tofu -chdir=stacks/github plan -out=changes.tfplan`
2. `tofu -chdir=stacks/github show -json changes.tfplan | bash tools/review-plan.sh`

The review must exit 0. Expected changes after import: the default branch moves from `main` to `develop`, the repository settings are aligned with the module (rebase merge off, merged branches deleted), Actions permissions require SHA pinning, and two rulesets per repository are created. If the plan wants to replace a repository or change `visibility` or `archived`, the review exits 1: fix the configuration to match the real repository, never apply.

## If an import fails

- `Cannot import non-existent remote object`: check the repository name and that the token can see the repository.
- A resource already in the state: run `tofu state list` and skip it.
- A wrong import: `tofu state rm '<address>'` removes it from the state only; GitHub is untouched.
