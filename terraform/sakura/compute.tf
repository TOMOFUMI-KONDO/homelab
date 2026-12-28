data "sakura_archive" "ubuntu" {
  os_type = "ubuntu2404"
}

# Ansible becomes root through sudo, and the ubuntu user of the public archive has no password.
resource "sakura_script" "sudo_nopasswd" {
  name  = "${local.name}-sudo-nopasswd"
  class = "shell"
  content = join("\n", [
    "#!/bin/bash",
    "# @sacloud-once",
    "echo 'ubuntu ALL=(ALL) NOPASSWD:ALL' > /etc/sudoers.d/90-ubuntu-nopasswd",
    "chmod 0440 /etc/sudoers.d/90-ubuntu-nopasswd",
    "",
  ])
}

resource "sakura_disk" "boot" {
  for_each = local.nodes

  name              = "${each.key}-boot"
  plan              = "ssd"
  connector         = "virtio"
  size              = 40
  source_archive_id = data.sakura_archive.ubuntu.id
}

# Longhorn keeps 2 replicas, one on each worker, on this disk. Ansible mounts it at /var/lib/longhorn.
resource "sakura_disk" "longhorn" {
  for_each = toset(local.workers)

  name      = "${each.key}-longhorn"
  plan      = "ssd"
  connector = "virtio"
  size      = 40
}

resource "sakura_server" "node" {
  for_each = local.nodes

  name   = each.key
  core   = each.value.core
  memory = each.value.memory
  disks = concat(
    [sakura_disk.boot[each.key].id],
    each.value.role == "worker" ? [sakura_disk.longhorn[each.key].id] : [],
  )

  # Only the first NIC can join the shared segment, which is the only one that reaches the internet.
  network_interface = [
    {
      upstream         = "shared"
      packet_filter_id = each.value.role == "control_plane" ? sakura_packet_filter.control_plane.id : sakura_packet_filter.worker.id
    },
    {
      upstream   = "networking_suite_subnet"
      subnet_srn = sakura_networking_suite_subnet.nodes.srn
    },
  ]

  disk_edit_parameter = {
    hostname        = each.key
    disable_pw_auth = true
    ssh_keys        = [var.ssh_public_key]

    script = [{
      id = sakura_script.sudo_nopasswd.id
    }]
  }
}
