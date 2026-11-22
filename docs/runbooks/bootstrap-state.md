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

6. Initialise the backend, delivering the values to this one program:

   ```bash
   ak secrets run \
     --env AWS_ACCESS_KEY_ID=AWS_ACCESS_KEY_ID \
     --env AWS_SECRET_ACCESS_KEY=AWS_SECRET_ACCESS_KEY \
     --env TF_VAR_state_passphrase=TF_VAR_state_passphrase \
     --env TF_VAR_state_bucket=TF_VAR_state_bucket \
     --env TF_VAR_state_endpoint=TF_VAR_state_endpoint \
     -- "$(command -v tofu)" -chdir=stacks/github init -input=false
   ```

   Later commands deliver `GITHUB_TOKEN` as well.

7. Prove locking works on R2. Start `tofu apply` and leave it at the confirmation prompt, which holds the lock. In a second terminal run `tofu plan -lock-timeout=0` with the same environment. It must fail with a state lock error, and a lock object (`github/terraform.tfstate.tflock`) must be visible in the bucket. Then answer **no** at the first prompt. Never confirm this apply. Record the outcome in the pull request, because the decision records cite it. If the second plan does not fail, only one person may apply at a time; note that risk.

8. Prove the state is encrypted. After the first state write, download `github/terraform.tfstate` from the bucket and check that it is not readable text: it must not contain the word `github_repository` in clear. The file holds an `encryption` metadata block and opaque data only.

## If something is lost

- Lost passphrase: the state cannot be read. Delete the state object, run `tofu init` again with a new passphrase, and import the repositories again as in the import runbook.
- Leaked R2 or GitHub token: revoke it in the provider, create a new one and run `ak secrets rotate <REF>`.
