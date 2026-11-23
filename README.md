# AriadnevFeed infra

OpenTofu configuration for the GitHub side of AriadnevFeed. It keeps the four product repositories (`ariadnev-feed`, `ariadnev-feed-backend`, `ariadnev-feed-frontend`, `ariadnev-feed-infra`) private, sets `develop` as the default branch, protects `main` and `develop` with rulesets, and restricts GitHub Actions to workflows pinned by full commit SHA with a read-only default token.

## What is managed

| Setting | Value |
|---|---|
| Visibility | `private`, written explicitly for every repository |
| Default branch | `develop` |
| Merge methods | Squash and merge commit on; rebase off; merged branches are deleted |
| Ruleset on `develop` | No direct push, no force push, no deletion; pull request required with zero approvals; squash and merge commit allowed |
| Ruleset on `main` | Same, but merge commit only |
| Required check | The check named `required`, once `enforce_checks` is `true` (it starts as `false`) |
| Actions | Every action and reusable workflow pinned by full SHA; default token is read-only; the workspace repository lets the owner's other repositories call its shared workflow |
| Safety | `prevent_destroy` on every repository, and `archive_on_destroy` so a destroy could only archive |

The pull request rule cannot stop a pull request from rewriting its own CI workflow, because one account owns every repository and no approval is required. The shared `policy` job, the agent guard and the workspace conformance gate cover that gap.

## Prerequisites

- OpenTofu at the version in `.opentofu-version` (`brew install opentofu`).
- `jq`, `shellcheck`, `lefthook`, `gitleaks` for the checks and hooks.
- For a plan or an apply only: the four credentials below, an R2 bucket for state, and the project owner's agreement. See [bootstrap the state backend](docs/runbooks/bootstrap-state.md).

| Environment variable | Holds |
|---|---|
| `AWS_ACCESS_KEY_ID`, `AWS_SECRET_ACCESS_KEY` | R2 token limited to the state bucket |
| `TF_VAR_state_passphrase` | Passphrase that encrypts state and plan files |
| `GITHUB_TOKEN` | Token for the GitHub provider |
| `TF_VAR_state_bucket`, `TF_VAR_state_endpoint` | R2 bucket name and S3 endpoint (not secret) |

## Everyday commands

Offline checks, the same ones CI runs (no credentials needed):

```bash
tofu fmt -check -recursive
tofu -chdir=stacks/github init -backend=false -input=false -lockfile=readonly
tofu -chdir=stacks/github validate
tofu -chdir=stacks/github test
bash tools/tests/review-plan.test.sh
```

Plan and review before any apply (credentials in the environment):

```bash
tofu -chdir=stacks/github init
tofu -chdir=stacks/github plan -out=changes.tfplan
tofu -chdir=stacks/github show -json changes.tfplan | bash tools/review-plan.sh
```

Review the changed attributes and refusal reasons before asking for approval. The [apply runbook](docs/runbooks/apply-changes.md) lists the changes the script refuses. Keep encrypted plan files in the repo directory where Git ignores `*.tfplan`.

## Runbooks

- [Bootstrap the state backend](docs/runbooks/bootstrap-state.md)
- [Import the existing repositories](docs/runbooks/import-repositories.md)
- [Apply changes](docs/runbooks/apply-changes.md)
- [Roll back](docs/runbooks/rollback.md)
- [Rotate the state passphrase](docs/runbooks/rotate-state-passphrase.md)

## Contributing

Read `AGENTS.md` first. Work on a `feature/*` or `chore/*` branch cut from `develop`, use Conventional Commits, and open a pull request; CI must be green, including the `required` job.
