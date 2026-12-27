output "dataset_mountpoints" {
  description = "Mountpoints of non-personal Terraform-managed ZFS datasets."
  value       = { for k, d in truenas_dataset.this : k => d.mountpoint if var.datasets[k].name_user_key == null }
}

output "nfs_share_paths" {
  description = "Exported paths of non-personal Terraform-managed NFS shares."
  value       = { for k, s in truenas_nfs_share.this : k => s.path if var.datasets[local.nfs_shares[k].dataset_key].name_user_key == null }
}

output "smb_shares" {
  description = "Names and paths of non-personal Terraform-managed SMB shares."
  value = {
    for k, s in truenas_smb_share.this : k => {
      name = s.name
      path = s.path
    } if var.datasets[local.smb_shares[k].dataset_key].name_user_key == null && local.smb_shares[k].name_user_key == null
  }
}

output "service_account_uids" {
  description = "Assigned UIDs of Terraform-managed service accounts."
  value       = { for k, u in truenas_user.service : k => u.uid }
}

output "group_gids" {
  description = "Assigned GIDs of Terraform-managed groups."
  value       = { for k, g in truenas_group.this : k => g.gid }
}
