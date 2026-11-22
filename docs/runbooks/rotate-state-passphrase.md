# Store and rotate the state passphrase

The passphrase encrypts the state and every plan file on the client, so the bucket only ever holds ciphertext. It is stored in two places: the AgentKit vault under `TF_VAR_state_passphrase`, and a copy in the project owner's own password manager. Losing both means losing the state; the repositories can then be imported again, nothing on GitHub is lost.

## Store

1. Generate a passphrase of at least 16 characters. The stack refuses a shorter one.

   ```bash
   openssl rand -base64 36
   ```

2. The owner stores it with `ak secrets set TF_VAR_state_passphrase` (the command prompts, so the value is never on a command line) and keeps a copy in the password manager.

## Rotate

Rotate on a schedule the owner chooses, and at once after a suspected leak. OpenTofu reads the state with the old key and writes it with the new one when a `fallback` is configured. The edit below is temporary and local: do not commit it.

1. Store the new passphrase under a new ref, `TF_VAR_state_passphrase_next`, with `ak secrets set`.
2. Edit `stacks/github/versions.tf` and `stacks/github/variables.tf` locally so that the current key becomes the fallback:

   - add a variable `state_passphrase_next` (sensitive);
   - add a second key provider and method that use `var.state_passphrase_next`, named `next`;
   - in the `state` and `plan` blocks, set `method` to the `next` method and add a `fallback { method = method.aes_gcm.state }` block.

   Do not rename the existing provider or method: the stored metadata names them.
3. Run `tofu plan` with both passphrases delivered, then, with the owner's agreement, `tofu apply -refresh-only` to rewrite the state with the new key.
4. Swap the roles in the vault: `ak secrets rotate TF_VAR_state_passphrase` with the new value, then delete `TF_VAR_state_passphrase_next`.
5. Revert the local edit with `git checkout -- stacks/github`, run `tofu init` and `tofu plan`. The plan must report no changes with only the new passphrase.
6. Remove old plan files: `rm -f stacks/github/*.tfplan`.

## Check

- `tofu plan` works with the new passphrase alone.
- A plan made before the rotation no longer applies; make a fresh one.
