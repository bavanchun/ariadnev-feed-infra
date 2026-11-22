# Behaviour of the github-repository module. The provider is replaced so the test needs no
# GitHub token and makes no network call; it checks what the configuration asks GitHub for.
mock_provider "github" {}

variables {
  github_owner     = "bavanchun"
  state_bucket     = "unit-test-bucket"
  state_endpoint   = "https://unit-test.invalid"
  state_passphrase = "unit-test-passphrase-only"
}

run "repository_settings" {
  command = plan

  module {
    source = "../../modules/github-repository"
  }

  variables {
    name        = "example"
    description = "Example repository"
  }

  assert {
    condition     = github_repository.this.visibility == "private"
    error_message = "The repository must be private."
  }

  assert {
    condition     = github_repository.this.archive_on_destroy == true
    error_message = "Destroying the resource must archive the repository, never delete it."
  }

  assert {
    condition = (
      github_repository.this.allow_squash_merge == true &&
      github_repository.this.allow_merge_commit == true &&
      github_repository.this.allow_rebase_merge == false &&
      github_repository.this.delete_branch_on_merge == true
    )
    error_message = "Squash and merge commit are on, rebase is off, and merged branches are deleted."
  }

  assert {
    condition = (
      github_repository.this.has_issues == true &&
      github_repository.this.has_projects == true &&
      github_repository.this.has_wiki == true
    )
    error_message = "Issues, projects and the wiki must stay on, as they are on the existing repositories."
  }

  assert {
    condition     = github_branch_default.this.branch == "develop"
    error_message = "The default branch must be develop."
  }

  assert {
    condition = (
      github_actions_repository_permissions.this.sha_pinning_required == true &&
      github_workflow_repository_permissions.this.default_workflow_permissions == "read" &&
      github_workflow_repository_permissions.this.can_approve_pull_request_reviews == false
    )
    error_message = "Actions must require full SHA pins and the default token must be read-only."
  }

  assert {
    condition     = length(github_actions_repository_access_level.this) == 0
    error_message = "A repository that only consumes workflows must not manage the access level."
  }
}

run "develop_ruleset_blocks_direct_changes" {
  command = plan

  module {
    source = "../../modules/github-repository"
  }

  variables {
    name        = "example"
    description = "Example repository"
  }

  assert {
    condition     = github_repository_ruleset.develop.enforcement == "active"
    error_message = "The develop ruleset must be active."
  }

  assert {
    condition     = one(github_repository_ruleset.develop.conditions[0].ref_name[0].include) == "refs/heads/develop"
    error_message = "The develop ruleset must target refs/heads/develop only."
  }

  assert {
    condition = (
      github_repository_ruleset.develop.rules[0].deletion == true &&
      github_repository_ruleset.develop.rules[0].non_fast_forward == true
    )
    error_message = "develop must refuse deletion and force pushes."
  }

  assert {
    condition = (
      toset(github_repository_ruleset.develop.rules[0].pull_request[0].allowed_merge_methods) == toset(["squash", "merge"]) &&
      github_repository_ruleset.develop.rules[0].pull_request[0].required_approving_review_count == 0
    )
    error_message = "develop takes squash and merge commit through a pull request with no required approvals."
  }

  assert {
    condition     = length(github_repository_ruleset.develop.bypass_actors) == 0
    error_message = "No actor may bypass the develop ruleset."
  }
}

run "main_ruleset_takes_merge_commits_only" {
  command = plan

  module {
    source = "../../modules/github-repository"
  }

  variables {
    name        = "example"
    description = "Example repository"
  }

  assert {
    condition     = one(github_repository_ruleset.main.conditions[0].ref_name[0].include) == "refs/heads/main"
    error_message = "The main ruleset must target refs/heads/main only."
  }

  assert {
    condition = (
      github_repository_ruleset.main.rules[0].deletion == true &&
      github_repository_ruleset.main.rules[0].non_fast_forward == true
    )
    error_message = "main must refuse deletion and force pushes."
  }

  assert {
    condition     = toset(github_repository_ruleset.main.rules[0].pull_request[0].allowed_merge_methods) == toset(["merge"])
    error_message = "main takes merge commits only."
  }

  assert {
    condition     = length(github_repository_ruleset.main.bypass_actors) == 0
    error_message = "No actor may bypass the main ruleset."
  }
}

# The value is set in every run below so the result never depends on settings.auto.tfvars.
run "required_check_is_absent_when_switched_off" {
  command = plan

  module {
    source = "../../modules/github-repository"
  }

  variables {
    name           = "example"
    description    = "Example repository"
    enforce_checks = false
  }

  assert {
    condition = (
      length(github_repository_ruleset.develop.rules[0].required_status_checks) == 0 &&
      length(github_repository_ruleset.main.rules[0].required_status_checks) == 0
    )
    error_message = "No status check is required while enforce_checks is false."
  }
}

run "required_check_is_enforced_when_switched_on" {
  command = plan

  module {
    source = "../../modules/github-repository"
  }

  variables {
    name           = "example"
    description    = "Example repository"
    enforce_checks = true
  }

  assert {
    condition = alltrue([
      for ruleset in [github_repository_ruleset.develop, github_repository_ruleset.main] :
      one(one(ruleset.rules[0].required_status_checks).required_check).context == "required"
    ])
    error_message = "Both rulesets must require the status check named required."
  }
}

run "workflow_provider_repository_manages_access_level" {
  command = plan

  module {
    source = "../../modules/github-repository"
  }

  variables {
    name                 = "example"
    description          = "Example repository"
    actions_access_level = "user"
  }

  assert {
    condition     = one(github_actions_repository_access_level.this).access_level == "user"
    error_message = "The repository that provides shared workflows must let the owner's repositories use them."
  }
}

run "rejects_an_unknown_access_level" {
  command = plan

  module {
    source = "../../modules/github-repository"
  }

  variables {
    name                 = "example"
    description          = "Example repository"
    actions_access_level = "everyone"
  }

  expect_failures = [var.actions_access_level]
}
