output "repository_names" {
  description = "Names of the repositories this stack manages."
  value       = sort(keys(local.repositories))
}
