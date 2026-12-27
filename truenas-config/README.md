# TrueNAS configuration

Manages TrueNAS SCALE (≥ 25.10) datasets, filesystem permissions/ACLs, NFS and
SMB shares, and local users/groups with the official
[truenas/truenas](https://registry.terraform.io/providers/truenas/truenas/latest/docs)
provider (WebSocket JSON-RPC 2.0 API).

## Design

- **Two-file SOPS split (zero secrets in state + private PII).**
  - `secrets.sops.yaml` is decrypted via the ephemeral `carlpett/sops` resource
    and feeds only provider credentials (`endpoint`, `api_key`, optional
    `ca_cert`) and write-only `truenas_user.password` attributes. Nothing from
    this file is ever persisted in state or plan files (requires Terraform ≥
    1.11).
  - `users.sops.yaml` is decrypted via `data "sops_file"` and holds personal
    user metadata (`username`, `full_name`, `email`, `uid`, `sshpubkey`) under
    symbolic keys (e.g. `primary`). This keeps personal data encrypted in the
    public repository while allowing Terraform to manage non-write-only
    attributes in the private Garage state.
- **Symbolic user keys in public HCL.** `terraform.tfvars` defines roles, group
  memberships, ACLs, and share mappings using symbolic keys (`primary`,
  `immich`, …) — real usernames stay inside `users.sops.yaml`.
- **Service accounts vs. human users.** Technical workload accounts live in
  `service_accounts` with `password_disabled = true`, `smb = false`, and
  `shell = "/usr/sbin/nologin"`.
- **Hard destroy guardrail.** Every `truenas_dataset` resource carries
  `lifecycle { prevent_destroy = true }` so Terraform can never accidentally
  delete live ZFS data.
- **Safe permission defaults.** Each dataset chooses either POSIX
  (`permissions`) or NFSv4/POSIX1E (`acl`), never both. `recursive` and
  `traverse` default to `false` so existing file trees are never rewritten
  unintentionally.
- **Least-privilege NFS exports.** NFS shares default to `hosts =
  var.cluster_node_ips` (the three Talos nodes) unless `hosts` or `networks`
  are overridden per share. SMB shares are unaffected and managed independently.
- **State backend = Garage** via the `s3` backend (`homelab/truenas.tfstate`)
  with native lockfiles, consistent with `../talos-config`. Note the circular
  dependency: Garage itself stores its NFS data and metadata snapshots on this
  NAS, so a full NAS outage requires recovering the NAS before Terraform can
  reach remote state.

## Setup

### 1. Create a dedicated TrueNAS API key

Create a dedicated administrative service account (e.g. `terraform`) on TrueNAS
and generate an API key for it. Verify TrueNAS presents a valid TLS certificate
(or export its CA certificate for `ca_cert`).

### 2. Create SOPS-encrypted files

The root `.sops.yaml` matches `truenas-config/.*` and encrypts the full YAML
document with the repository Age key.

Create `secrets.yaml` (gitignored) and encrypt it to `secrets.sops.yaml`:

```yaml
truenas:
  endpoint: wss://truenas.homelab/api/current
  api_key: "1-xxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxx"
  # Optional: PEM CA certificate if using an internal CA instead of Let's Encrypt
  # ca_cert: |
  #   -----BEGIN CERTIFICATE-----
  #   ...
  #   -----END CERTIFICATE-----
user_passwords:
  # Optional write-only passwords keyed by symbolic human_users key.
  # Omit a user here to leave its existing TrueNAS password unmanaged.
  primary: "replace-with-strong-password"
```

```sh
sops --encrypt truenas-config/secrets.yaml > truenas-config/secrets.sops.yaml
rm truenas-config/secrets.yaml
```

If you manage human/SMB users, create `users.yaml` (gitignored) and encrypt it
to `users.sops.yaml`:

```yaml
users:
  primary:
    username: "real-username"
    full_name: "Full Name"
    email: "user@example.com"
    uid: 1000
    # sshpubkey: "ssh-ed25519 AAAA..."
```

```sh
sops --encrypt truenas-config/users.yaml > truenas-config/users.sops.yaml
rm truenas-config/users.yaml
```

### 3. Initialize Terraform

Export the Garage S3 credentials (same as for `talos-config`) and initialize:

```sh
cd truenas-config
terraform init
```

## Brownfield discovery & import

Run the following **read-only** snippet via SSH on TrueNAS to collect the exact
IDs, ZFS GUIDs, ACLs, shares, and non-builtin users/groups needed for
`terraform.tfvars` and `imports.tf`:

```sh
# Datasets (includes guid required for truenas_dataset import)
midclt call pool.dataset.query '[]' \
  '{"select":["id","name","guid","mountpoint","comments","acltype",
    "aclmode","compression","atime","recordsize","quota","refquota",
    "readonly","sync","snapdir"]}' | jq .

# NFS shares (id is imported as a string, e.g. "1")
midclt call sharing.nfs.query | jq .

# SMB shares (id is imported as a number, e.g. 1)
midclt call sharing.smb.query | jq .

# Non-builtin local users & groups
midclt call user.query '[["builtin","=",false]]' \
  '{"select":["id","uid","username","full_name","email","group",
    "groups","home","shell","smb","password_disabled","locked"]}' | jq .
midclt call group.query '[["builtin","=",false]]' \
  '{"select":["id","gid","group","smb","users"]}' | jq .

# Inspect permissions/ACL on a specific dataset mountpoint
midclt call filesystem.stat '"/mnt/Personal/ClusterBackups"' | jq '{uid,gid,mode,acl}'
midclt call filesystem.getacl '"/mnt/Personal/Fotos"' | jq '{acltype,uid,gid,trivial,acl}'
```

Adopt resources incrementally:

1. Add the matching entries to `terraform.tfvars` (and `users.sops.yaml` for
   human users).
2. Add the corresponding `import` blocks to `imports.tf` (see commented
   examples in `imports.tf`).
3. Run `terraform plan` and adjust attributes until Terraform plans **only
   imports and 0 in-place updates or replacements**.
4. Run `terraform apply`, then remove the completed `import` blocks in a
   follow-up commit.

## Configuration examples

Dataset with POSIX permissions and multiple NFS shares (root + subpath):

```hcl
datasets = {
  dokumente = {
    name = "Personal/Dokumente"

    permissions = {
      owner = "primary"
      group = "documents"
      mode  = "0770"
    }

    nfs_shares = {
      paperless_consume = {
        subpath = "paperless-eingang"
        comment = "Paperless-ngx consume folder"
      }
      paperless_media = {
        subpath = "paperless-media"
        comment = "Paperless-ngx media folder"
      }
    }
  }
}
```

Multiprotocol dataset (NFS for cluster + SMB for LAN clients) with NFSv4 ACL:

```hcl
datasets = {
  fotos = {
    name    = "Personal/Fotos"
    acltype = "nfsv4"

    acl = {
      owner = "primary"
      group = "media"
      entries = [
        {
          tag   = "owner@"
          type  = "ALLOW"
          perms = { BASIC = "FULL_CONTROL" }
          flags = { BASIC = "INHERIT" }
        },
        {
          tag   = "USER"
          user  = "immich"
          type  = "ALLOW"
          perms = { BASIC = "MODIFY" }
          flags = { BASIC = "INHERIT" }
        },
        {
          tag   = "GROUP"
          group = "media"
          type  = "ALLOW"
          perms = { BASIC = "READ" }
          flags = { BASIC = "INHERIT" }
        },
      ]
    }

    nfs_shares = {
      root   = { comment = "Jellyfin and Immich external library" }
      thumbs = { subpath = "thumbs", comment = "Immich thumbnails" }
    }

    smb_shares = {
      fotos = {
        name    = "Fotos"
        purpose = "MULTIPROTOCOL_SHARE"
        comment = "Shared photo library"
      }
    }
  }
}
```

## Notes & cautions

- **Password rotation:** `truenas_user.password` is write-only and invisible to
  plans. After updating a password in `secrets.sops.yaml`, bump
  `password_wo_version` on the corresponding entry in `human_users` and apply.
- **Changing `acltype`:** Modifying `acltype` on an existing `truenas_dataset`
  forces dataset replacement, which `prevent_destroy = true` deliberately
  blocks.
- **New nested datasets:** If you create a brand-new parent and child dataset
  at the same time, apply the parent first (`terraform apply
  -target='truenas_dataset.this["parent"]'`) so ZFS creates the parent before
  the child.
- **POSIX1E ACLs:** TrueNAS requires exactly one `MASK` entry whenever a
  POSIX1E ACL includes any named `USER` or `GROUP` entry, and canonicalizes
  entry order (`USER_OBJ`, `USER`, `GROUP_OBJ`, `MASK`, `OTHER`).
