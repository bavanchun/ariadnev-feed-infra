# Bootstrap the state backend

Run this once, before the first `tofu init`. The project owner does steps 1 to 4; an agent starts at step 5. Never use local state as a substitute: if a credential is missing, stop and report which one.

## What exists afterwards

- A private Cloudflare R2 bucket that holds the state object `github/terraform.tfstate` and a lock object next to it.
- Credentials in the vault under the exact names below. No value is ever written to a file, a chat or a document.

| Vault ref | Holds | Secret |
|---|---|---|
| `AWS_ACCESS_KEY_ID`, `AWS_SECRET_ACCESS_KEY` | R2 API token limited to the state bucket, object read and write only | yes |
| `TF_VAR_state_passphrase` | Passphrase that encrypts the state and the plan files, at least 16 characters | yes |
| `GITHUB_TOKEN` | Token for the GitHub provider | yes |
| `TF_VAR_state_bucket` | Name of the state bucket | no |
| `TF_VAR_state_endpoint` | `https://<account id>.r2.cloudflarestorage.com` | no |

## Owner steps

1. In the Cloudflare dashboard, create an R2 bucket for state. Keep it private: no public access, no custom domain.
2. Create an R2 API token with **Object Read & Write** on that one bucket and no other permission or bucket. Do not use an account-wide token.
3. Create a GitHub token. Prefer a fine-grained personal access token limited to the four product repositories, with **Administration** (read and write), **Contents** (read) and **Metadata** (read), and an expiry date. If you choose to reuse the token of a `gh` session instead, record that decision in the decision records.
4. Generate the passphrase and keep a copy in your own password manager, because losing it makes the state unreadable:

   ```bash
   openssl rand -base64 36
   ```

   Store each value with `ak secrets set <REF>` (it prompts for the value). Store the bucket name and endpoint the same way.

## Agent steps

5. Check that every ref exists. This prints metadata only, never a value:

   ```bash
   ak secrets list --json | jq -r '.data[].ref' | grep -E '^(AWS_ACCESS_KEY_ID|AWS_SECRET_ACCESS_KEY|TF_VAR_state_passphrase|GITHUB_TOKEN|TF_VAR_state_bucket|TF_VAR_state_endpoint)$'
   ```

   If one is missing, stop and ask the owner for it.

6. Let the vault hand the values to `tofu`. Two operator-only steps come first, and an agent cannot do them:

   - The owner pins the agent once with `ak secrets trust <agent> --refresh` in an interactive terminal.
   - The owner approves one exec grant for each variable below, for the resolved path of the `tofu` binary (`readlink -f "$(command -v tofu)"`, for example `/opt/homebrew/Cellar/opentofu/1.13.9/bin/tofu`), with `ak secrets approve` in their own terminal. A grant is tied to the path, so a new `tofu` version needs new grants. Keep the `--purpose` text identical in the request and in every run.

   Then initialise the backend. Every later command in the runbooks uses the same wrapper, and adds `GITHUB_TOKEN`:

   ```bash
   ak secrets run --purpose "OpenTofu state backend and GitHub stack" \
     --env AWS_ACCESS_KEY_ID=AWS_ACCESS_KEY_ID \
     --env AWS_SECRET_ACCESS_KEY=AWS_SECRET_ACCESS_KEY \
     --env TF_VAR_state_passphrase=TF_VAR_state_passphrase \
     --env TF_VAR_state_bucket=TF_VAR_state_bucket \
     --env TF_VAR_state_endpoint=TF_VAR_state_endpoint \
     -- /opt/homebrew/Cellar/opentofu/1.13.9/bin/tofu -chdir=stacks/github init -input=false
   ```

7. Prove locking works on R2. Start `tofu apply` with its input coming from a pipe that only ever sends `no`, so it stops at the confirmation prompt while it holds the lock. Never confirm this apply; an empty state would plan to create resources.

   ```bash
   { sleep 90; echo no; } | ak secrets run ...same options as step 6, plus GITHUB_TOKEN... \
     -- <tofu path> -chdir=stacks/github apply -input=true -lock-timeout=0 \
        -target='module.repository["ariadnev-feed-infra"].github_branch_default.this' &
   ```

   While it waits, run `tofu -chdir=stacks/github plan -lock-timeout=0` with the same wrapper. It must fail with `Error acquiring the state lock`, status `412 PreconditionFailed`, and print the holder's lock info. The lock object is `github/terraform.tfstate.tflock` next to the state object; list the bucket to see it. When the timer ends the apply prints `Apply cancelled.` Record the outcome in the pull request, because the decision records cite it. If the second plan does not fail, only one person may apply at a time; note that risk.

8. Prove the state is encrypted. After the first state write, download `github/terraform.tfstate` from the bucket and check that it is not readable text: it must not contain the word `github_repository` in clear. The file holds an `encryption` metadata block and opaque data only.

## If something is lost

- Lost passphrase: the state cannot be read. Delete the state object, run `tofu init` again with a new passphrase, and import the repositories again as in the import runbook.
- Leaked R2 or GitHub token: revoke it in the provider, create a new one and run `ak secrets rotate <REF>`.
