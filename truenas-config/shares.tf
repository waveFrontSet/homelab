locals {
  nfs_shares = merge({}, [
    for ds_key, ds in var.datasets : {
      for share_key, share in ds.nfs_shares : "${ds_key}/${share_key}" => merge(share, {
        dataset_key = ds_key
      })
    }
  ]...)

  smb_shares = merge({}, [
    for ds_key, ds in var.datasets : {
      for share_key, share in ds.smb_shares : "${ds_key}/${share_key}" => merge(share, {
        dataset_key = ds_key
      })
    }
  ]...)
}

resource "truenas_nfs_share" "this" {
  for_each = local.nfs_shares

  path = each.value.subpath != null ? "${truenas_dataset.this[each.value.dataset_key].mountpoint}/${trimprefix(each.value.subpath, "/")}" : truenas_dataset.this[each.value.dataset_key].mountpoint

  comment = each.value.comment
  enabled = each.value.enabled
  ro      = each.value.ro

  # Restrict NFS exports to the Talos nodes by default unless hosts or networks
  # are explicitly overridden on the share. SMB shares are unaffected.
  hosts    = each.value.hosts != null ? each.value.hosts : (each.value.networks == null ? var.cluster_node_ips : [])
  networks = each.value.networks != null ? each.value.networks : []

  maproot_user  = each.value.maproot_user != null ? try(local.user_names[each.value.maproot_user], each.value.maproot_user) : null
  maproot_group = each.value.maproot_group != null ? try(local.group_names[each.value.maproot_group], each.value.maproot_group) : null
  mapall_user   = each.value.mapall_user != null ? try(local.user_names[each.value.mapall_user], each.value.mapall_user) : null
  mapall_group  = each.value.mapall_group != null ? try(local.group_names[each.value.mapall_group], each.value.mapall_group) : null
  security      = each.value.security
}

resource "truenas_smb_share" "this" {
  for_each = local.smb_shares

  name = each.value.name_user_key != null ? local.user_identities[each.value.name_user_key].username : each.value.name
  path = each.value.subpath != null ? "${truenas_dataset.this[each.value.dataset_key].mountpoint}/${trimprefix(each.value.subpath, "/")}" : truenas_dataset.this[each.value.dataset_key].mountpoint

  comment   = each.value.comment
  enabled   = each.value.enabled
  browsable = each.value.browsable
  abe       = each.value.abe
  ro        = each.value.ro
  purpose   = each.value.purpose
  options   = each.value.options
}
