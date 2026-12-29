locals {
  datasets_with_permissions = {
    for k, ds in var.datasets : k => ds.permissions
    if ds.permissions != null
  }

  datasets_with_acl = {
    for k, ds in var.datasets : k => ds.acl
    if ds.acl != null
  }

  # Expand compact NFSv4 shorthand (owner@ + GROUP + extra users, all ALLOW/INHERIT)
  # or pass through explicit raw `entries` verbatim for custom/POSIX1E ACLs.
  acl_entries = {
    for k, acl in local.datasets_with_acl : k => acl.entries != null ? [
      for e in acl.entries : merge(
        {
          tag   = e.tag
          perms = { for pk, pv in e.perms : pk => pv if pv != null }
        },
        e.type != null ? { type = e.type } : {},
        e.flags != null ? { flags = { for fk, fv in e.flags : fk => fv if fv != null } } : {},
        e.default != null ? { default = e.default } : {},
        e.who != null ? { who = e.who } : {},
        e.user != null ? { id    = local.user_uids[e.user] } : (
          e.group != null ? { id = local.group_gids[e.group] } : (
            e.id != null ? { id = e.id } : {}
          )
        ),
      )
      ] : concat(
      [
        {
          tag   = "owner@"
          type  = "ALLOW"
          perms = { BASIC = acl.owner_perm }
          flags = { BASIC = "INHERIT" }
        },
        {
          tag   = "GROUP"
          id    = acl.group != null ? local.group_gids[acl.group] : acl.gid
          type  = "ALLOW"
          perms = { BASIC = acl.group_perm }
          flags = { BASIC = "INHERIT" }
        },
      ],
      [
        for u in acl.users : {
          tag   = "USER"
          id    = u.user != null ? local.user_uids[u.user] : u.id
          type  = "ALLOW"
          perms = { BASIC = u.perm }
          flags = { BASIC = "INHERIT" }
        }
      ],
    )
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
  entries   = jsonencode(local.acl_entries[each.key])
}
