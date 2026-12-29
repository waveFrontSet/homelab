resource "truenas_acme_dns_authenticator" "cloudflare" {
  name = "cloudflare"

  attributes = jsonencode({
    authenticator = "cloudflare"
  })

  # Write-only overlay keeps the Cloudflare API token out of Terraform state.
  attributes_secrets_wo = jsonencode({
    api_token = local.cloudflare_api_token
  })
  attributes_secrets_wo_version = var.cloudflare_api_token_wo_version
}

resource "truenas_certificate" "ui_csr" {
  name             = "truenas_ui_csr"
  create_type      = "CERTIFICATE_CREATE_CSR"
  key_type         = "EC"
  ec_curve         = "SECP256R1"
  digest_algorithm = "SHA256"
  common           = local.acme_domain
  san              = [local.acme_domain]
  email            = local.acme_email
  # Keep the generated private key on TrueNAS only; never store it in state.
  store_privatekey = false
}

resource "truenas_certificate" "ui_acme" {
  name               = "truenas_ui_acme"
  create_type        = "CERTIFICATE_CREATE_ACME"
  csr_id             = truenas_certificate.ui_csr.id
  acme_directory_uri = "https://acme-v02.api.letsencrypt.org/directory"
  tos                = true
  renew_days         = 30

  dns_mapping = {
    (local.acme_domain) = truenas_acme_dns_authenticator.cloudflare.id
  }
}

resource "truenas_system_general" "this" {
  ui_certificate = truenas_certificate.ui_acme.id
}
