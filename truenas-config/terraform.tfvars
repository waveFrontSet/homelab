# TrueNAS currently uses a self-signed TLS certificate.
truenas_insecure = true

# Talos node IPs permitted by default on NFS shares (mirrors talos-config/terraform.tfvars).
cluster_node_ips = [
  "192.168.2.102",
  "192.168.2.103",
  "192.168.2.104",
]

groups = {}

service_accounts = {}

human_users = {
  primary = {
    group_id = 110
    shell    = "/usr/bin/zsh"
  }
  partner = {
    group_id = 111
    shell    = "/usr/sbin/nologin"
  }
}

datasets = {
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

    nfs_shares = {
      cluster = {
        comment = "Scraper configs"
      }
    }

    smb_shares = {
      smb = {
        name    = "scraper"
        purpose = "DEFAULT_SHARE"
      }
    }
  }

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

    nfs_shares = {
      cluster = {}
    }

    smb_shares = {
      smb = {
        name    = "Audiobooks"
        purpose = "DEFAULT_SHARE"
      }
    }
  }

  cluster_backups = {
    name    = "Personal/ClusterBackups"
    acltype = "nfsv4"
    aclmode = "PASSTHROUGH"
    atime   = "OFF"

    permissions = {
      uid  = 0
      gid  = 0
      mode = "0777"
    }

    nfs_shares = {
      cluster = {}
    }
  }

  dokumente = {
    name    = "Personal/Dokumente"
    acltype = "nfsv4"
    aclmode = "PASSTHROUGH"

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
    name = "Personal/Fotos"

    permissions = {
      uid  = 0
      gid  = 0
      mode = "0777"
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

    nfs_shares = {
      cluster = {}
    }
  }

  fotos_immich_encoded_video = {
    name = "Personal/Fotos-Immich/encoded-video"

    nfs_shares = {
      cluster = {}
    }
  }

  garage_metadata = {
    name    = "Personal/Garage-Metadata"
    acltype = "nfsv4"
    aclmode = "PASSTHROUGH"
    atime   = "OFF"

    nfs_shares = {
      cluster = {}
    }

    smb_shares = {
      smb = {
        name    = "Garage-Metadata"
        purpose = "DEFAULT_SHARE"
      }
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

    nfs_shares = {
      cluster = {}
    }

    smb_shares = {
      smb = {
        name    = "Musik"
        purpose = "DEFAULT_SHARE"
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

    nfs_shares = {
      lan = {
        hosts = []
      }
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

    nfs_shares = {
      cluster = {}
    }

    smb_shares = {
      smb = {
        name    = "Videos"
        purpose = "DEFAULT_SHARE"
      }
    }
  }

  videos_armrip = {
    name = "Personal/Videos/ARMRIP"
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
