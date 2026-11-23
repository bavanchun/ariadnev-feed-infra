# The token comes from the GITHUB_TOKEN environment variable and is never written to a file.
provider "github" {
  owner = var.github_owner
}
