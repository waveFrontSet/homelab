# Talos node IPs permitted by default on NFS shares (mirrors talos-config/terraform.tfvars).
cluster_node_ips = [
  "192.168.2.102",
  "192.168.2.103",
  "192.168.2.104",
]

cloudflare_api_token_wo_version = "2"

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
  homepage = {
    gid = 3104
    smb = false
  }
}

privileges = {
  homepage_readonly = {
    name         = "Homepage Read-Only"
    local_groups = ["homepage"]
    roles        = ["READONLY_ADMIN"]
    web_shell    = false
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
  homepage = {
    full_name = "Homepage Dashboard (Read-Only)"
    uid       = 3104
    group     = "homepage"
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
      owner = "primary"
      group = "family"
      users = [{ user = "scraper", perm = "READ" }]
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
      owner = "primary"
      group = "family"
      users = [{ user = "jellyfin", perm = "MODIFY" }]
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
      owner = "cluster_storage"
      group = "cluster_storage"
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
      owner = "primary"
      group = "family"
      users = [{ user = "cluster_storage", perm = "MODIFY" }]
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
      owner = "primary"
      group = "family"
      users = [
        # Built-in TrueNAS `apps` user (Immich)
        { id = 568, perm = "MODIFY" },
        { user = "jellyfin", perm = "MODIFY" },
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
    name    = "Personal/Fotos-Immich"
    acltype = "nfsv4"
    aclmode = "PASSTHROUGH"

    acl = {
      uid        = 568
      group      = "family"
      owner_perm = "FULL_CONTROL"
      group_perm = "READ"
    }

    nfs_shares = {
      cluster = {
        # Map Talos node root to `apps` (568:568) so runc can traverse
        # /usr/src/app/upload when mounting nested NFS sub-mounts
        # (encoded-video, thumbs) on top of it.
        maproot_user  = "apps"
        maproot_group = "apps"
      }
    }

    smb_shares = {
      smb = {
        name    = "Fotos-Immich"
        subpath = "library"
        purpose = "MULTIPROTOCOL_SHARE"
        ro      = true
      }
    }

    smb_shares = {
      smb = {
        name    = "Fotos-Immich"
        subpath = "library"
        purpose = "MULTIPROTOCOL_SHARE"
        ro      = true
      }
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
      owner = "garage"
      group = "cluster_storage"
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
      owner = "primary"
      group = "family"
      users = [{ user = "jellyfin", perm = "MODIFY" }]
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
      owner = "primary"
      group = "family"
      users = [{ user = "jellyfin", perm = "MODIFY" }]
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
      uid   = 568
      group = "family"
      users = [{ user = "jellyfin", perm = "MODIFY" }]
    }
  }

  personal_primary = {
    name          = "Personal"
    name_user_key = "primary"
    acltype       = "nfsv4"
    aclmode       = "PASSTHROUGH"
    atime         = "OFF"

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

    smb_shares = {
      smb = {
        name_user_key = "partner"
        purpose       = "DEFAULT_SHARE"
      }
    }
  }
}
