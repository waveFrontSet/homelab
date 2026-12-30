variable "secrets_file" {
  description = "Path to the SOPS-encrypted file containing ephemeral secrets (TrueNAS endpoint, API key, and write-only user passwords)."
  type        = string
  default     = "secrets.sops.yaml"
}

variable "users_file" {
  description = "Path to the SOPS-encrypted file containing personal identity metadata (username, full_name, email, uid, sshpubkey) keyed by symbolic names from var.human_users."
  type        = string
  default     = "users.sops.yaml"
}

variable "config_file" {
  description = "Path to the SOPS-encrypted file containing non-secret sensitive config (ACME domain and email) that stays encrypted in git."
  type        = string
  default     = "config.sops.yaml"
}

variable "cloudflare_api_token_wo_version" {
  description = "Version trigger for the write-only Cloudflare API token on the TrueNAS ACME DNS authenticator. Bump after rotating cloudflare.api_token in secrets.sops.yaml."
  type        = number
  default     = 1
}

variable "truenas_ca_cert_path" {
  description = "Optional path to a PEM-encoded CA certificate file for verifying TrueNAS TLS (supports ~ expansion). Mutually exclusive with truenas_insecure = true."
  type        = string
  default     = null
}

variable "truenas_insecure" {
  description = "Skip TLS certificate verification when connecting to TrueNAS. Mutually exclusive with truenas_ca_cert_path."
  type        = bool
  default     = false
}

variable "cluster_node_ips" {
  description = "Default list of Kubernetes node IPs allowed on NFS shares when neither hosts nor networks are explicitly set on a share."
  type        = list(string)
  default = [
    "192.168.2.102",
    "192.168.2.103",
    "192.168.2.104",
  ]
}

variable "groups" {
  description = "Local TrueNAS groups keyed by symbolic name. If name is omitted, the map key is used."
  type = map(object({
    name = optional(string)
    gid  = optional(number)
    smb  = optional(bool, false)
  }))
  default = {}
}

variable "privileges" {
  description = "Local TrueNAS RBAC privileges mapping managed groups to predefined roles (e.g. READONLY_ADMIN)."
  type = map(object({
    name         = optional(string)
    local_groups = list(string)
    roles        = list(string)
    web_shell    = optional(bool, false)
  }))
  default = {}
}

variable "service_accounts" {
  description = "Non-interactive service accounts (e.g. for Kubernetes workload UIDs). Always created with password_disabled = true and smb = false."
  type = map(object({
    username        = optional(string)
    full_name       = string
    uid             = optional(number)
    group           = optional(string)
    group_id        = optional(number)
    group_create    = optional(bool)
    groups          = optional(list(string), [])
    extra_group_ids = optional(list(number), [])
    home            = optional(string, "/var/empty")
    shell           = optional(string, "/usr/sbin/nologin")
    locked          = optional(bool, false)
  }))
  default = {}

  validation {
    condition     = alltrue([for u in var.service_accounts : !(u.group != null && u.group_id != null)])
    error_message = "Set either group (symbolic key in var.groups) or group_id (numeric TrueNAS group ID), not both."
  }
}

variable "human_users" {
  description = "Human/SMB users keyed by symbolic name (e.g. primary, partner). Personal metadata is read from users.sops.yaml and optional write-only passwords from secrets.sops.yaml."
  type = map(object({
    group               = optional(string)
    group_id            = optional(number)
    group_create        = optional(bool)
    groups              = optional(list(string), [])
    extra_group_ids     = optional(list(number), [])
    smb                 = optional(bool, true)
    shell               = optional(string)
    home                = optional(string)
    home_mode           = optional(string)
    password_disabled   = optional(bool, false)
    password_wo_version = optional(number)
    locked              = optional(bool, false)
  }))
  default = {}

  validation {
    condition     = alltrue([for u in var.human_users : !(u.group != null && u.group_id != null)])
    error_message = "Set either group (symbolic key in var.groups) or group_id (numeric TrueNAS group ID), not both."
  }
}

variable "datasets" {
  description = "Managed ZFS datasets keyed by logical name. Each dataset can optionally define either POSIX permissions or an ACL (never both), plus 0..n NFS and SMB shares (root or subpath)."
  type = map(object({
    name          = string
    name_user_key = optional(string)
    comments      = optional(string)
    acltype       = optional(string)
    aclmode       = optional(string)
    share_type    = optional(string)
    compression   = optional(string)
    atime         = optional(string)
    recordsize    = optional(string)
    quota         = optional(number)
    refquota      = optional(number)
    readonly      = optional(string)
    sync          = optional(string)
    snapdir       = optional(string)

    permissions = optional(object({
      owner     = optional(string)
      uid       = optional(number)
      group     = optional(string)
      gid       = optional(number)
      mode      = optional(string)
      recursive = optional(bool, false)
      traverse  = optional(bool, false)
    }))

    acl = optional(object({
      owner      = optional(string)
      uid        = optional(number)
      group      = optional(string)
      gid        = optional(number)
      recursive  = optional(bool, false)
      traverse   = optional(bool, false)
      owner_perm = optional(string, "FULL_CONTROL")
      group_perm = optional(string, "MODIFY")
      users = optional(list(object({
        user = optional(string)
        id   = optional(number)
        perm = string
      })), [])
      entries = optional(list(object({
        tag   = string
        type  = optional(string)
        user  = optional(string)
        group = optional(string)
        id    = optional(number)
        who   = optional(string)
        perms = object({
          BASIC             = optional(string)
          READ              = optional(bool)
          WRITE             = optional(bool)
          EXECUTE           = optional(bool)
          READ_DATA         = optional(bool)
          WRITE_DATA        = optional(bool)
          APPEND_DATA       = optional(bool)
          READ_NAMED_ATTRS  = optional(bool)
          WRITE_NAMED_ATTRS = optional(bool)
          DELETE            = optional(bool)
          DELETE_CHILD      = optional(bool)
          READ_ATTRIBUTES   = optional(bool)
          WRITE_ATTRIBUTES  = optional(bool)
          READ_ACL          = optional(bool)
          WRITE_ACL         = optional(bool)
          WRITE_OWNER       = optional(bool)
          SYNCHRONIZE       = optional(bool)
        })
        flags = optional(object({
          BASIC                = optional(string)
          FILE_INHERIT         = optional(bool)
          DIRECTORY_INHERIT    = optional(bool)
          NO_PROPAGATE_INHERIT = optional(bool)
          INHERIT_ONLY         = optional(bool)
          INHERITED            = optional(bool)
        }))
        default = optional(bool)
      })))
    }))

    nfs_shares = optional(map(object({
      subpath       = optional(string)
      comment       = optional(string)
      enabled       = optional(bool, true)
      ro            = optional(bool, false)
      hosts         = optional(list(string))
      networks      = optional(list(string))
      maproot_user  = optional(string)
      maproot_group = optional(string)
      mapall_user   = optional(string)
      mapall_group  = optional(string)
      security      = optional(list(string))
    })), {})

    smb_shares = optional(map(object({
      name          = optional(string)
      name_user_key = optional(string)
      subpath       = optional(string)
      comment       = optional(string)
      enabled       = optional(bool, true)
      browsable     = optional(bool, true)
      abe           = optional(bool)
      ro            = optional(bool)
      purpose       = optional(string)
      options = optional(object({
        aapl_name_mangling    = optional(bool)
        acl                   = optional(bool)
        auto_dataset_creation = optional(bool)
        auto_snapshot         = optional(bool)
        auxsmbconf            = optional(string)
        dataset_naming_schema = optional(string)
        durablehandle         = optional(bool)
        guestok               = optional(bool)
        home                  = optional(bool)
        hostsallow            = optional(list(string))
        hostsdeny             = optional(list(string))
        recyclebin            = optional(bool)
        shadowcopy            = optional(bool)
        streams               = optional(bool)
        timemachine           = optional(bool)
        timemachine_quota     = optional(number)
      }))
    })), {})
  }))
  default = {}

  validation {
    condition     = alltrue([for d in var.datasets : !(d.permissions != null && d.acl != null)])
    error_message = "A dataset may define either permissions (POSIX) or acl (NFSv4/POSIX1E), not both."
  }

  validation {
    condition = alltrue([
      for d in var.datasets :
      d.permissions == null ? true : (!(d.permissions.owner != null && d.permissions.uid != null) && !(d.permissions.group != null && d.permissions.gid != null))
    ])
    error_message = "In dataset permissions, set either owner or uid (and either group or gid), not both."
  }

  validation {
    condition = alltrue([
      for d in var.datasets :
      d.acl == null ? true : (!(d.acl.owner != null && d.acl.uid != null) && !(d.acl.group != null && d.acl.gid != null))
    ])
    error_message = "In dataset acl, set either owner or uid (and either group or gid), not both."
  }

  validation {
    condition = alltrue([
      for d in var.datasets :
      d.acl == null ? true : !(d.acl.entries != null && length(d.acl.users) > 0)
    ])
    error_message = "In dataset acl, set either raw entries or shorthand users, not both."
  }

  validation {
    condition = alltrue([
      for d in var.datasets :
      d.acl == null || d.acl.entries != null ? true : (d.acl.group != null || d.acl.gid != null)
    ])
    error_message = "In dataset acl shorthand mode (entries omitted), group or gid must be set."
  }

  validation {
    condition = alltrue(flatten([
      for d in var.datasets :
      d.acl == null ? [] : [
        for u in d.acl.users : (u.user != null) != (u.id != null)
      ]
    ]))
    error_message = "Each entry in acl.users must set either user or id, not both."
  }

  validation {
    condition = alltrue(flatten([
      for d in var.datasets : [
        for s in d.smb_shares :
        (s.name != null) != (s.name_user_key != null)
      ]
    ]))
    error_message = "Each SMB share must set either name or name_user_key, not both."
  }
}
