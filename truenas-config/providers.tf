provider "sops" {}

provider "truenas" {
  endpoint = local.truenas_endpoint
  api_key  = local.truenas_api_key
  ca_cert  = local.truenas_ca_cert
  insecure = var.truenas_insecure
}
