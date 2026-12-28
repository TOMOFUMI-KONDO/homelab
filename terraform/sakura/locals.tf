locals {
  name = "homelab"

  # Networking Suite is offered only in is1a, is1b, is1c and tk1b.
  zone   = "is1a"
  region = "is1"

  control_plane = "sakura-k8s-cp01"
  workers       = ["sakura-k8s-worker01", "sakura-k8s-worker02"]

  nodes = merge(
    { (local.control_plane) = { role = "control_plane", core = 2, memory = 2 } },
    { for name in local.workers : name => { role = "worker", core = 2, memory = 4 } },
  )
}
