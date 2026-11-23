# One entry per repository of the workspace. The names must match .policy/repos.txt; the stack
# test compares the two lists. Removing an entry would archive the repository, so the module
# forbids destroy and tools/review-plan.sh refuses any plan that deletes a resource.
locals {
  repositories = {
    "ariadnev-feed" = {
      description          = "AriadnevFeed workspace: shared rules, plans and docs"
      default_branch       = "develop"
      actions_access_level = "user"
    }
    "ariadnev-feed-backend" = {
      description          = "AriadnevFeed backend: .NET API and ingestion worker"
      default_branch       = "develop"
      actions_access_level = null
    }
    "ariadnev-feed-frontend" = {
      description          = "AriadnevFeed web: TanStack Start on Cloudflare Workers"
      default_branch       = "develop"
      actions_access_level = null
    }
    "ariadnev-feed-infra" = {
      description          = "AriadnevFeed infrastructure as code"
      default_branch       = "develop"
      actions_access_level = null
    }
  }
}

module "repository" {
  source   = "../../modules/github-repository"
  for_each = local.repositories

  name                 = each.key
  description          = each.value.description
  default_branch       = each.value.default_branch
  enforce_checks       = var.enforce_checks
  actions_access_level = each.value.actions_access_level
}
