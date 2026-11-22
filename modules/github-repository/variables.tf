variable "name" {
  description = "Repository name without the owner."
  type        = string

  validation {
    condition     = can(regex("^[A-Za-z0-9._-]+$", var.name))
    error_message = "name must be a bare repository name without the owner."
  }
}

variable "description" {
  description = "Repository description shown on GitHub."
  type        = string
}

variable "default_branch" {
  description = "Default branch of the repository. The branch must already exist."
  type        = string
  default     = "develop"
}

variable "enforce_checks" {
  description = "Require the status check named in required_check before merging into main and develop."
  type        = bool
  default     = false
}

variable "required_check" {
  description = "Name of the status check that gathers every CI job."
  type        = string
  default     = "required"
}

variable "actions_access_level" {
  description = "Who may use this repository's reusable workflows: none, user, organization or enterprise. Leave null for repositories that only consume workflows."
  type        = string
  default     = null

  validation {
    condition     = var.actions_access_level == null || contains(["none", "user", "organization", "enterprise"], coalesce(var.actions_access_level, "none"))
    error_message = "actions_access_level must be null, none, user, organization or enterprise."
  }
}
