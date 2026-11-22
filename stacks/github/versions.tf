terraform {
  required_version = "1.13.9"

  required_providers {
    github = {
      source  = "integrations/github"
      version = "6.13.0"
    }
  }

  # State lives in a Cloudflare R2 bucket through the S3 API. Credentials come from
  # AWS_ACCESS_KEY_ID and AWS_SECRET_ACCESS_KEY; the bucket and endpoint come from variables
  # that carry no secret. Locking uses a lock object in the same bucket.
  backend "s3" {
    bucket = var.state_bucket
    key    = "github/terraform.tfstate"
    region = "auto"

    endpoints = {
      s3 = var.state_endpoint
    }

    use_path_style              = true
    use_lockfile                = true
    skip_credentials_validation = true
    skip_region_validation      = true
    skip_requesting_account_id  = true
    skip_metadata_api_check     = true
    skip_s3_checksum            = true
  }

  # State and plan files are encrypted on the client before they leave the machine. The
  # enforced flag makes OpenTofu refuse an unencrypted state or plan.
  encryption {
    key_provider "pbkdf2" "state" {
      passphrase = var.state_passphrase
    }

    method "aes_gcm" "state" {
      keys = key_provider.pbkdf2.state
    }

    state {
      method   = method.aes_gcm.state
      enforced = true
    }

    plan {
      method   = method.aes_gcm.state
      enforced = true
    }
  }
}
