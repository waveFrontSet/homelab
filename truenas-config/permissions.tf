locals {
  datasets_with_permissions = {
    for k, ds in var.datasets : k => ds.permissions
    if ds.permissions != null
  }

  datasets_with_acl = {
    for k, ds in var.datasets : k => ds.acl
    if ds.acl != null
  }
}

resource "truenas_filesystem_permissions" "this" {
  for_each = local.datasets_with_permissions

  path      = truenas_dataset.this[each.key].mountpoint
  uid       = each.value.owner != null ? local.user_uids[each.value.owner] : each.value.uid
  gid       = each.value.group != null ? local.group_gids[each.value.group] : each.value.gid
  mode      = each.value.mode
  recursive = each.value.recursive
  traverse  = each.value.traverse
}

resource "truenas_filesystem_acl" "this" {
  for_each = local.datasets_with_acl

  path      = truenas_dataset.this[each.key].mountpoint
  uid       = each.value.owner != null ? local.user_uids[each.value.owner] : each.value.uid
  gid       = each.value.group != null ? local.group_gids[each.value.group] : each.value.gid
  recursive = each.value.recursive
  traverse  = each.value.traverse

  entries = jsonencode([
    for e in each.value.entries : merge(
      {
        tag   = e.tag
        perms = { for k, v in e.perms : k => v if v != null }
      },
      e.type != null ? { type = e.type } : {},
      e.flags != null ? { flags = { for k, v in e.flags : k => v if v != null } } : {},
      e.default != null ? { default = e.default } : {},
      e.who != null ? { who = e.who } : {},
      e.user != null ? { id    = local.user_uids[e.user] } : (
        e.group != null ? { id = local.group_gids[e.group] } : (
          e.id != null ? { id = e.id } : {}
        )
      ),
    )
  ])
}
