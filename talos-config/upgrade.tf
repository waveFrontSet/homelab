# In-place Talos upgrades. The provider has no upgrade resource (config-apply
# does NOT trigger an install), so version/extension changes are driven here via
# `talosctl upgrade`. All nodes are upgraded sequentially in a single resource
# so Terraform can never upgrade nodes in parallel (protecting etcd quorum) and
# aborts immediately if any node fails. Each node is idempotent (skipped if
# already on target) and gated on Talos health, Longhorn volume health, and
# Garage readiness before continuing.
resource "terraform_data" "upgrade" {
  depends_on = [talos_machine_configuration_apply.this]

  triggers_replace = [
    talos_image_factory_schematic.this.id,
    var.talos_version,
    join(",", [for k in sort(keys(var.nodes)) : "${k}:${var.nodes[k].ip}"]),
  ]

  provisioner "local-exec" {
    environment = {
      NODES     = join(" ", [for k in sort(keys(var.nodes)) : "${k}:${var.nodes[k].ip}"])
      IMAGE     = local.installer_image
      VERSION   = var.talos_version
      SCHEMATIC = talos_image_factory_schematic.this.id
    }
    command = <<-EOT
      set -eu

      wait_storage_healthy() {
        node="$1"
        deadline=$(( $(date +%s) + 1800 ))
        echo "==> Waiting for Longhorn (node $node + volumes) and Garage to be healthy..."
        while :; do
          if node_json=$(kubectl -n longhorn-system get nodes.longhorn.io "$node" -o json 2>/dev/null) \
             && vols_json=$(kubectl -n longhorn-system get volumes.longhorn.io -o json 2>/dev/null); then
            lh_node_ok=$(printf '%s' "$node_json" | jq -r '
              ([.status.conditions[]? | select(.type == "Ready" and .status == "True")] | length > 0)
              and
              ([.status.conditions[]? | select(.type == "Schedulable" and .status == "True")] | length > 0)
            ')
            unhealthy_vols=$(printf '%s' "$vols_json" | jq -r '
              [.items[]
                | select(
                    .status.state == "attaching"
                    or .status.state == "detaching"
                    or (.status.state == "attached" and .status.robustness != "healthy")
                  )
                | "\(.metadata.name)(\(.status.state)/\(.status.robustness))"
              ] | join(", ")
            ')
            if [ "$lh_node_ok" = "true" ] && [ -z "$unhealthy_vols" ]; then
              break
            fi
            status="lh_node_ok=$lh_node_ok unhealthy_vols=[$${unhealthy_vols:-none}]"
          else
            status="kubernetes API not ready"
          fi
          if [ "$(date +%s)" -ge "$deadline" ]; then
            echo "Timed out waiting for Longhorn: $status" >&2
            exit 1
          fi
          echo "    waiting: $status"
          sleep 10
        done

        kubectl -n garage rollout status statefulset/garage-release --timeout=10m
        kubectl -n garage wait --for=condition=Ready pod/garage-release-0 --timeout=10m
      }

      for entry in $NODES; do
        name=$${entry%%:*}
        ip=$${entry#*:}
        cur_ver=$(talosctl version -n "$ip" --json | jq -r .version.tag)
        cur_sch=$(talosctl get extensions -n "$ip" -o json \
          | jq -r 'select(.spec.metadata.name=="schematic").spec.metadata.version')
        if [ "$cur_ver" = "$VERSION" ] && [ "$cur_sch" = "$SCHEMATIC" ]; then
          echo "==> $name ($ip) already on $VERSION ($SCHEMATIC) — skipping"
          continue
        fi
        wait_storage_healthy "$name"
        echo "==> Upgrading $name ($ip) from $cur_ver to $VERSION..."
        talosctl upgrade -n "$ip" --image "$IMAGE" --timeout 30m
        talosctl health -n "$ip" --wait-timeout 60m
        wait_storage_healthy "$name"
      done
    EOT
  }
}

locals {
  k8s_upgrade_node = sort([for n in var.nodes : n.ip if n.machine_type == "controlplane"])[0]
}

resource "terraform_data" "upgrade_k8s" {
  count = var.kubernetes_version == null ? 0 : 1

  depends_on = [terraform_data.upgrade]

  triggers_replace = [var.kubernetes_version]

  provisioner "local-exec" {
    environment = {
      NODE    = local.k8s_upgrade_node
      VERSION = var.kubernetes_version
    }
    command = <<-EOT
      set -eu
      talosctl upgrade-k8s -n "$NODE" --to "$VERSION"
    EOT
  }
}
