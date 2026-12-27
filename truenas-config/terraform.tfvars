# Talos node IPs permitted by default on NFS shares (mirrors talos-config/terraform.tfvars).
cluster_node_ips = [
  "192.168.2.102",
  "192.168.2.103",
  "192.168.2.104",
]

# Populate groups, service_accounts, human_users, and datasets iteratively
# alongside matching import blocks in imports.tf (see README.md for the
# read-only discovery snippet).

groups = {}

service_accounts = {}

human_users = {}

datasets = {}

truenas_insecure = true
