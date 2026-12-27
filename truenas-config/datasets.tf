resource "truenas_dataset" "this" {
  for_each = var.datasets

  name        = each.value.name_user_key != null ? "${each.value.name}/${local.user_identities[each.value.name_user_key].username}" : each.value.name
  comments    = each.value.comments
  acltype     = each.value.acltype
  aclmode     = each.value.aclmode
  share_type  = each.value.share_type
  compression = each.value.compression
  atime       = each.value.atime
  recordsize  = each.value.recordsize
  quota       = each.value.quota
  refquota    = each.value.refquota
  readonly    = each.value.readonly
  sync        = each.value.sync
  snapdir     = each.value.snapdir

  # Hard guardrail: Terraform must never destroy ZFS datasets holding live data.
  lifecycle {
    prevent_destroy = true
  }
}
