resource "truenas_group" "this" {
  for_each = var.groups

  name = coalesce(each.value.name, each.key)
  gid  = each.value.gid
  smb  = each.value.smb
}

resource "truenas_privilege" "this" {
  for_each = var.privileges

  name         = coalesce(each.value.name, each.key)
  local_groups = [for g in each.value.local_groups : truenas_group.this[g].gid]
  roles        = each.value.roles
  web_shell    = each.value.web_shell
}

resource "truenas_user" "service" {
  for_each = var.service_accounts

  username     = coalesce(each.value.username, each.key)
  full_name    = each.value.full_name
  uid          = each.value.uid
  group        = each.value.group != null ? truenas_group.this[each.value.group].id : each.value.group_id
  group_create = each.value.group_create
  groups = length(each.value.groups) + length(each.value.extra_group_ids) > 0 ? concat(
    [for g in each.value.groups : truenas_group.this[g].id],
    each.value.extra_group_ids,
  ) : null

  home              = each.value.home
  shell             = each.value.shell
  password_disabled = true
  smb               = false
  locked            = each.value.locked
}

resource "truenas_user" "human" {
  for_each = var.human_users

  username     = local.user_identities[each.key].username
  full_name    = local.user_identities[each.key].full_name
  email        = try(local.user_identities[each.key].email, null)
  uid          = try(local.user_identities[each.key].uid, null)
  group        = each.value.group != null ? truenas_group.this[each.value.group].id : each.value.group_id
  group_create = each.value.group_create
  groups = length(each.value.groups) + length(each.value.extra_group_ids) > 0 ? concat(
    [for g in each.value.groups : truenas_group.this[g].id],
    each.value.extra_group_ids,
  ) : null

  home                = each.value.home != null ? each.value.home : try(local.user_identities[each.key].home, null)
  home_mode           = each.value.home_mode
  shell               = each.value.shell
  smb                 = each.value.smb
  sshpubkey           = try(local.user_identities[each.key].sshpubkey, null)
  password_disabled   = each.value.password_disabled
  password            = try(local.user_passwords[each.key], null)
  password_wo_version = each.value.password_wo_version
  locked              = each.value.locked
}

locals {
  # Symbolic user/group lookup maps consumed by permissions.tf and shares.tf.
  # Keeps public HCL free of real usernames while preserving readable references.
  user_uids = merge(
    { for k, u in truenas_user.service : k => u.uid },
    { for k, u in truenas_user.human : k => u.uid },
  )

  user_names = merge(
    { for k, u in truenas_user.service : k => u.username },
    { for k, u in truenas_user.human : k => u.username },
  )

  group_gids  = { for k, g in truenas_group.this : k => g.gid }
  group_names = { for k, g in truenas_group.this : k => g.name }
}
