resource "github_repository" "this" {
  name        = var.name
  description = var.description
  visibility  = "private"

  # Written out so an apply keeps these features as they are. A repository setting left out of the
  # configuration is not "unchanged": the provider would send false for it.
  has_issues   = true
  has_projects = true
  has_wiki     = true

  allow_merge_commit     = true
  allow_squash_merge     = true
  allow_rebase_merge     = false
  delete_branch_on_merge = true

  archive_on_destroy = true

  lifecycle {
    prevent_destroy = true
  }
}

resource "github_branch_default" "this" {
  repository = github_repository.this.name
  branch     = var.default_branch
}

# develop takes working branches by squash and the back-merge from main by merge commit.
resource "github_repository_ruleset" "develop" {
  name        = "develop"
  repository  = github_repository.this.name
  target      = "branch"
  enforcement = "active"

  conditions {
    ref_name {
      include = ["refs/heads/develop"]
      exclude = []
    }
  }

  rules {
    deletion         = true
    non_fast_forward = true

    pull_request {
      required_approving_review_count = 0
      allowed_merge_methods           = ["squash", "merge"]
    }

    dynamic "required_status_checks" {
      for_each = var.enforce_checks ? [1] : []
      content {
        required_check {
          context = var.required_check
        }
      }
    }
  }
}

# main only takes release and hotfix branches, and only by merge commit.
resource "github_repository_ruleset" "main" {
  name        = "main"
  repository  = github_repository.this.name
  target      = "branch"
  enforcement = "active"

  conditions {
    ref_name {
      include = ["refs/heads/main"]
      exclude = []
    }
  }

  rules {
    deletion         = true
    non_fast_forward = true

    pull_request {
      required_approving_review_count = 0
      allowed_merge_methods           = ["merge"]
    }

    dynamic "required_status_checks" {
      for_each = var.enforce_checks ? [1] : []
      content {
        required_check {
          context = var.required_check
        }
      }
    }
  }
}

resource "github_actions_repository_permissions" "this" {
  repository           = github_repository.this.name
  enabled              = true
  allowed_actions      = "all"
  sha_pinning_required = true
}

resource "github_workflow_repository_permissions" "this" {
  repository                       = github_repository.this.name
  default_workflow_permissions     = "read"
  can_approve_pull_request_reviews = false
}

resource "github_actions_repository_access_level" "this" {
  count = var.actions_access_level == null ? 0 : 1

  repository   = github_repository.this.name
  access_level = var.actions_access_level
}
