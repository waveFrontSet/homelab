output "dataset_mountpoints" {
  description = "Mountpoints of Terraform-managed ZFS datasets."
  value       = { for k, d in truenas_dataset.this : k => d.mountpoint }
}

output "nfs_share_paths" {
  description = "Exported paths of Terraform-managed NFS shares."
  value       = { for k, s in truenas_nfs_share.this : k => s.path }
}

output "smb_shares" {
  description = "Names and paths of Terraform-managed SMB shares."
  value = {
    for k, s in truenas_smb_share.this : k => {
      name = s.name
      path = s.path
    }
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
