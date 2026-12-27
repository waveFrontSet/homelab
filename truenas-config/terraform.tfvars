# TrueNAS currently uses a self-signed TLS certificate.
truenas_insecure = true

# Talos node IPs permitted by default on NFS shares (mirrors talos-config/terraform.tfvars).
cluster_node_ips = [
  "192.168.2.102",
  "192.168.2.103",
  "192.168.2.104",
]

groups = {
  family = {
    gid = 3100
    smb = true
  }
  cluster_storage = {
    gid = 1000
    smb = false
  }
  jellyfin = {
    gid = 3102
    smb = false
  }
  scraper = {
    gid = 3103
    smb = false
  }
}

# Built-in TrueNAS user/group `apps` (568:568) is used by Immich and ARMRIP and
# referenced directly by numeric ID rather than managed here.
service_accounts = {
  cluster_storage = {
    full_name = "Kubernetes Cluster Storage (Paperless & NFS Provisioner)"
    uid       = 501
    group     = "cluster_storage"
  }
  garage = {
    full_name = "Garage S3 Object Store"
    uid       = 1000
    group     = "cluster_storage"
  }
  jellyfin = {
    full_name = "Jellyfin Media Server"
    uid       = 3102
    group     = "jellyfin"
  }
  scraper = {
    full_name = "LCG Scraper CronJob"
    uid       = 3103
    group     = "scraper"
  }
}

human_users = {
  primary = {
    group_id = 110
    groups   = ["family"]
    # Keep built-in TrueNAS admin roles: 40 = builtin_administrators,
    # 42 = truenas_sharing_administrators.
    extra_group_ids = [40, 42]
    shell           = "/usr/bin/zsh"
  }
  partner = {
    group_id = 111
    groups   = ["family"]
    shell    = "/usr/sbin/nologin"
  }
}

# Note on `recursive = true`: set temporarily for the initial permission
# migration so existing files pick up the new ACLs (traverse stays false, so
# child datasets are never crossed). Flip back to false (omit) after applying.
datasets = {
  # --- Pool: Configs ---

  configs = {
    name        = "Configs"
    acltype     = "posix"
    aclmode     = "DISCARD"
    atime       = "OFF"
    compression = "lz4"
  }

  configs_scraper = {
    name    = "Configs/scraper"
    acltype = "nfsv4"
    aclmode = "PASSTHROUGH"
    atime   = "OFF"

    acl = {
      owner     = "primary"
      group     = "family"
      recursive = true
      entries = [
        {
          tag   = "owner@"
          type  = "ALLOW"
          perms = { BASIC = "FULL_CONTROL" }
          flags = { BASIC = "INHERIT" }
        },
        {
          tag   = "GROUP"
          group = "family"
          type  = "ALLOW"
          perms = { BASIC = "MODIFY" }
          flags = { BASIC = "INHERIT" }
        },
        {
          tag   = "USER"
          user  = "scraper"
          type  = "ALLOW"
          perms = { BASIC = "READ" }
          flags = { BASIC = "INHERIT" }
        },
      ]
    }

    nfs_shares = {
      cluster = {
        comment = "Scraper configs"
        ro      = true
      }
    }

    smb_shares = {
      smb = {
        name    = "scraper"
        purpose = "MULTIPROTOCOL_SHARE"
      }
    }
  }

  # --- Pool: Personal ---

  personal = {
    name        = "Personal"
    acltype     = "posix"
    aclmode     = "DISCARD"
    atime       = "OFF"
    compression = "lz4"
  }

  audiobooks = {
    name    = "Personal/Audiobooks"
    acltype = "nfsv4"
    aclmode = "PASSTHROUGH"
    atime   = "OFF"

    acl = {
      owner     = "primary"
      group     = "family"
      recursive = true
      entries = [
        {
          tag   = "owner@"
          type  = "ALLOW"
          perms = { BASIC = "FULL_CONTROL" }
          flags = { BASIC = "INHERIT" }
        },
        {
          tag   = "GROUP"
          group = "family"
          type  = "ALLOW"
          perms = { BASIC = "MODIFY" }
          flags = { BASIC = "INHERIT" }
        },
        {
          tag   = "USER"
          user  = "jellyfin"
          type  = "ALLOW"
          perms = { BASIC = "MODIFY" }
          flags = { BASIC = "INHERIT" }
        },
      ]
    }

    nfs_shares = {
      cluster = {}
    }

    smb_shares = {
      smb = {
        name    = "Audiobooks"
        purpose = "MULTIPROTOCOL_SHARE"
      }
    }
  }

  cluster_backups = {
    name    = "Personal/ClusterBackups"
    acltype = "nfsv4"
    aclmode = "PASSTHROUGH"
    atime   = "OFF"

    acl = {
      owner     = "cluster_storage"
      group     = "cluster_storage"
      recursive = true
      entries = [
        {
          tag   = "owner@"
          type  = "ALLOW"
          perms = { BASIC = "FULL_CONTROL" }
          flags = { BASIC = "INHERIT" }
        },
        {
          tag   = "GROUP"
          group = "cluster_storage"
          type  = "ALLOW"
          perms = { BASIC = "MODIFY" }
          flags = { BASIC = "INHERIT" }
        },
      ]
    }

    nfs_shares = {
      cluster = {}
    }
  }

  dokumente = {
    name    = "Personal/Dokumente"
    acltype = "nfsv4"
    aclmode = "PASSTHROUGH"

    acl = {
      owner     = "primary"
      group     = "family"
      recursive = true
      entries = [
        {
          tag   = "owner@"
          type  = "ALLOW"
          perms = { BASIC = "FULL_CONTROL" }
          flags = { BASIC = "INHERIT" }
        },
        {
          tag   = "GROUP"
          group = "family"
          type  = "ALLOW"
          perms = { BASIC = "MODIFY" }
          flags = { BASIC = "INHERIT" }
        },
        {
          tag   = "USER"
          user  = "cluster_storage"
          type  = "ALLOW"
          perms = { BASIC = "MODIFY" }
          flags = { BASIC = "INHERIT" }
        },
      ]
    }

    nfs_shares = {
      cluster = {}
    }

    smb_shares = {
      smb = {
        name    = "Dokumente"
        purpose = "MULTIPROTOCOL_SHARE"
      }
    }
  }

  dokumente_primary = {
    name          = "Personal/Dokumente"
    name_user_key = "primary"
  }

  fotos = {
    name    = "Personal/Fotos"
    acltype = "nfsv4"
    aclmode = "PASSTHROUGH"

    acl = {
      owner     = "primary"
      group     = "family"
      recursive = true
      entries = [
        {
          tag   = "owner@"
          type  = "ALLOW"
          perms = { BASIC = "FULL_CONTROL" }
          flags = { BASIC = "INHERIT" }
        },
        {
          tag   = "GROUP"
          group = "family"
          type  = "ALLOW"
          perms = { BASIC = "MODIFY" }
          flags = { BASIC = "INHERIT" }
        },
        {
          # Built-in TrueNAS `apps` user (Immich)
          tag   = "USER"
          id    = 568
          type  = "ALLOW"
          perms = { BASIC = "MODIFY" }
          flags = { BASIC = "INHERIT" }
        },
        {
          tag   = "USER"
          user  = "jellyfin"
          type  = "ALLOW"
          perms = { BASIC = "MODIFY" }
          flags = { BASIC = "INHERIT" }
        },
      ]
    }

    nfs_shares = {
      cluster = {}
    }

    smb_shares = {
      smb = {
        name    = "Fotos"
        purpose = "MULTIPROTOCOL_SHARE"
      }
    }
  }

  fotos_immich = {
    name = "Personal/Fotos-Immich"

    permissions = {
      uid  = 568
      gid  = 568
      mode = "0770"
    }

    nfs_shares = {
      cluster = {}
    }
  }

  fotos_immich_encoded_video = {
    name = "Personal/Fotos-Immich/encoded-video"

    permissions = {
      uid  = 568
      gid  = 568
      mode = "0770"
    }

    nfs_shares = {
      cluster = {}
    }
  }

  garage_metadata = {
    name    = "Personal/Garage-Metadata"
    acltype = "nfsv4"
    aclmode = "PASSTHROUGH"
    atime   = "OFF"

    acl = {
      owner     = "garage"
      group     = "cluster_storage"
      recursive = true
      entries = [
        {
          tag   = "owner@"
          type  = "ALLOW"
          perms = { BASIC = "FULL_CONTROL" }
          flags = { BASIC = "INHERIT" }
        },
        {
          tag   = "GROUP"
          group = "cluster_storage"
          type  = "ALLOW"
          perms = { BASIC = "MODIFY" }
          flags = { BASIC = "INHERIT" }
        },
      ]
    }

    nfs_shares = {
      cluster = {}
    }
  }

  home = {
    name = "Personal/home"
  }

  musik = {
    name    = "Personal/Musik"
    acltype = "nfsv4"
    aclmode = "PASSTHROUGH"
    atime   = "OFF"

    acl = {
      owner     = "primary"
      group     = "family"
      recursive = true
      entries = [
        {
          tag   = "owner@"
          type  = "ALLOW"
          perms = { BASIC = "FULL_CONTROL" }
          flags = { BASIC = "INHERIT" }
        },
        {
          tag   = "GROUP"
          group = "family"
          type  = "ALLOW"
          perms = { BASIC = "MODIFY" }
          flags = { BASIC = "INHERIT" }
        },
        {
          tag   = "USER"
          user  = "jellyfin"
          type  = "ALLOW"
          perms = { BASIC = "MODIFY" }
          flags = { BASIC = "INHERIT" }
        },
      ]
    }

    nfs_shares = {
      cluster = {}
    }

    smb_shares = {
      smb = {
        name    = "Musik"
        purpose = "MULTIPROTOCOL_SHARE"
      }
    }
  }

  # Per-user TimeMachine child datasets are managed dynamically by TrueNAS
  # (auto_dataset_creation = true, dataset_naming_schema = "%U").
  timemachine = {
    name    = "Personal/TimeMachineBackup"
    acltype = "nfsv4"
    aclmode = "PASSTHROUGH"
    atime   = "OFF"

    permissions = {
      uid   = 0
      group = "family"
      mode  = "0770"
    }

    smb_shares = {
      smb = {
        name    = "TimeMachineBackup"
        purpose = "TIMEMACHINE_SHARE"
        options = {
          auto_dataset_creation = true
          auto_snapshot         = true
          dataset_naming_schema = "%U"
          timemachine_quota     = 0
        }
      }
    }
  }

  videos = {
    name    = "Personal/Videos"
    acltype = "nfsv4"
    aclmode = "PASSTHROUGH"
    atime   = "OFF"

    acl = {
      owner     = "primary"
      group     = "family"
      recursive = true
      entries = [
        {
          tag   = "owner@"
          type  = "ALLOW"
          perms = { BASIC = "FULL_CONTROL" }
          flags = { BASIC = "INHERIT" }
        },
        {
          tag   = "GROUP"
          group = "family"
          type  = "ALLOW"
          perms = { BASIC = "MODIFY" }
          flags = { BASIC = "INHERIT" }
        },
        {
          tag   = "USER"
          user  = "jellyfin"
          type  = "ALLOW"
          perms = { BASIC = "MODIFY" }
          flags = { BASIC = "INHERIT" }
        },
      ]
    }

    nfs_shares = {
      cluster = {}
    }

    smb_shares = {
      smb = {
        name    = "Videos"
        purpose = "MULTIPROTOCOL_SHARE"
      }
    }
  }

  videos_armrip = {
    name = "Personal/Videos/ARMRIP"

    acl = {
      uid       = 568
      group     = "family"
      recursive = true
      entries = [
        {
          tag   = "owner@"
          type  = "ALLOW"
          perms = { BASIC = "FULL_CONTROL" }
          flags = { BASIC = "INHERIT" }
        },
        {
          tag   = "GROUP"
          group = "family"
          type  = "ALLOW"
          perms = { BASIC = "MODIFY" }
          flags = { BASIC = "INHERIT" }
        },
        {
          tag   = "USER"
          user  = "jellyfin"
          type  = "ALLOW"
          perms = { BASIC = "MODIFY" }
          flags = { BASIC = "INHERIT" }
        },
      ]
    }
  }

  personal_primary = {
    name          = "Personal"
    name_user_key = "primary"
    acltype       = "nfsv4"
    aclmode       = "PASSTHROUGH"
    atime         = "OFF"

    nfs_shares = {
      lan = {
        hosts = []
      }
    }

    smb_shares = {
      smb = {
        name_user_key = "primary"
        purpose       = "DEFAULT_SHARE"
      }
    }
  }

  personal_partner = {
    name          = "Personal"
    name_user_key = "partner"
    acltype       = "nfsv4"
    aclmode       = "PASSTHROUGH"
    atime         = "OFF"

    nfs_shares = {
      lan = {
        hosts = []
      }
    }

    smb_shares = {
      smb = {
        name_user_key = "partner"
        purpose       = "DEFAULT_SHARE"
      }
    }
  }
}
