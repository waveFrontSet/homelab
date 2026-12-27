provider "sops" {}

provider "truenas" {
  endpoint = local.truenas_endpoint
  api_key  = local.truenas_api_key
  ca_cert  = var.truenas_ca_cert_path != null ? pathexpand(var.truenas_ca_cert_path) : null
  insecure = var.truenas_insecure ? true : null
}
