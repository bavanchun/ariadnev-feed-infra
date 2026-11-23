# The repositories this stack manages must be the repositories the shared policy lists.
# The provider is replaced so the test needs no GitHub token and makes no network call.
mock_provider "github" {}

variables {
  github_owner     = "bavanchun"
  state_bucket     = "unit-test-bucket"
  state_endpoint   = "https://unit-test.invalid"
  state_passphrase = "unit-test-passphrase-only"
}

run "repository_list_matches_policy_file" {
  command = plan

  assert {
    condition = toset(output.repository_names) == toset([
      for line in split("\n", file("../../.policy/repos.txt")) :
      trimprefix(split(" ", line)[0], "bavanchun/")
      if length(trimspace(line)) > 0 && !startswith(trimspace(line), "#")
    ])
    error_message = "The repositories in stacks/github/main.tf differ from .policy/repos.txt."
  }
}

run "every_repository_is_private" {
  command = plan

  assert {
    condition     = alltrue([for name, repo in module.repository : repo.visibility == "private"])
    error_message = "Every repository must be private."
  }
}
