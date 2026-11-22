variable "github_owner" {
  description = "GitHub account that owns the repositories."
  type        = string
}

variable "enforce_checks" {
  description = "Require the check named required before merging into main and develop."
  type        = bool
  default     = false
}

variable "state_bucket" {
  description = "Name of the R2 bucket that holds the state. Not a secret."
  type        = string
}

variable "state_endpoint" {
  description = "S3 endpoint of the R2 account, https://<account id>.r2.cloudflarestorage.com. Not a secret."
  type        = string
}

variable "state_passphrase" {
  description = "Passphrase that encrypts state and plan files. Supply it as TF_VAR_state_passphrase."
  type        = string
  sensitive   = true

  validation {
    condition     = length(var.state_passphrase) >= 16
    error_message = "state_passphrase must have at least 16 characters."
  }
}
