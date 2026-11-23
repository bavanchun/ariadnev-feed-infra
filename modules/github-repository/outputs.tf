output "repository_id" {
  description = "GitHub numeric id of the repository."
  value       = github_repository.this.repo_id
}

output "visibility" {
  description = "Visibility the repository is configured with."
  value       = github_repository.this.visibility
}

output "develop_ruleset_id" {
  description = "GitHub id of the ruleset that protects develop."
  value       = github_repository_ruleset.develop.ruleset_id
}

output "main_ruleset_id" {
  description = "GitHub id of the ruleset that protects main."
  value       = github_repository_ruleset.main.ruleset_id
}
