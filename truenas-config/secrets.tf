# Decrypt TrueNAS API credentials and write-only user passwords at apply time.
# As an ephemeral resource, nothing produced here is ever written to state or
# plan files (requires Terraform >= 1.11).
ephemeral "sops_file" "secrets" {
  source_file = var.secrets_file
  input_type  = "yaml"
}

# Decrypt personal user identity metadata (usernames, full names, emails, SSH
# public keys) keyed by the symbolic names declared in var.human_users. Kept
# encrypted in this public repository; readable by Terraform in the private
# Garage state backend for non-write-only resource attributes.
data "sops_file" "users" {
  count = length(var.human_users) > 0 ? 1 : 0

  source_file = var.users_file
  input_type  = "yaml"
}

# Decrypt non-secret private config (ACME domain and email). Kept encrypted in
# git; stored in the private Garage state for non-write-only certificate fields.
data "sops_file" "config" {
  source_file = var.config_file
  input_type  = "yaml"
}

locals {
  secrets_raw          = yamldecode(ephemeral.sops_file.secrets.raw)
  truenas_endpoint     = local.secrets_raw.truenas.endpoint
  truenas_api_key      = local.secrets_raw.truenas.api_key
  cloudflare_api_token = local.secrets_raw.cloudflare.api_token
  user_passwords       = try(local.secrets_raw.user_passwords, {})

  user_identities = length(var.human_users) > 0 ? try(yamldecode(data.sops_file.users[0].raw).users, {}) : {}

  config_raw  = yamldecode(data.sops_file.config.raw)
  acme_domain = local.config_raw.acme.domain
  acme_email  = local.config_raw.acme.email
}
