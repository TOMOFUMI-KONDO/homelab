# Node-to-node traffic, including kubelet, etcd clients and the Cilium VXLAN tunnels, stays on this subnet.
# A subnet cannot reach the internet, so each node also keeps a shared segment NIC with a global IP.
resource "sakura_networking_suite_subnet_group" "main" {
  name               = local.name
  ipv4_address_range = "10.10.0.0/16"
  region             = local.region
}

resource "sakura_networking_suite_subnet" "nodes" {
  name               = "${local.name}-nodes"
  ipv4_address_range = "10.10.0.0/24"
  zone               = local.zone
  subnet_group_srn   = sakura_networking_suite_subnet_group.main.srn
}

resource "sakura_packet_filter" "control_plane" {
  name = "${local.name}-control-plane"
}

resource "sakura_packet_filter" "worker" {
  name = "${local.name}-worker"
}

locals {
  # Packet filters are stateless. These rules let replies to outbound connections back in, through the
  # Linux ephemeral port range, and drop everything else.
  common_tail_rules = [
    {
      protocol         = "tcp"
      destination_port = "32768-60999"
      allow            = true
      description      = "Replies to outbound TCP"
    },
    {
      protocol         = "udp"
      destination_port = "32768-60999"
      allow            = true
      description      = "Replies to outbound UDP"
    },
    {
      protocol    = "icmp"
      allow       = true
      description = "ICMP"
    },
    {
      protocol    = "fragment"
      allow       = true
      description = "Fragments"
    },
    {
      protocol    = "ip"
      allow       = false
      description = "Deny all"
    },
  ]

  # GSLB health checks come from these ranges. Sakura adds ranges over time, and a GSLB keeps the ranges
  # current at its creation. See https://manual.sakura.ad.jp/cloud/appliance/gslb/index.html
  gslb_health_check_cidrs = [
    "27.133.134.208/28",
    "27.133.140.32/28",
    "133.242.241.0/28",
    "133.242.248.16/28",
    "153.120.86.80/28",
    "153.125.135.176/28",
    "163.43.18.192/28",
    "163.43.246.160/28",
  ]
}

resource "sakura_packet_filter_rules" "control_plane" {
  packet_filter_id = sakura_packet_filter.control_plane.id

  expression = concat(
    [for cidr in var.allowed_source_cidrs : {
      protocol         = "tcp"
      source_network   = cidr
      destination_port = "22"
      allow            = true
      description      = "SSH"
    }],
    [for cidr in var.allowed_source_cidrs : {
      protocol         = "tcp"
      source_network   = cidr
      destination_port = "6443"
      allow            = true
      description      = "Kubernetes API"
    }],
    local.common_tail_rules,
  )
}

resource "sakura_packet_filter_rules" "worker" {
  packet_filter_id = sakura_packet_filter.worker.id

  expression = concat(
    [for cidr in var.allowed_source_cidrs : {
      protocol         = "tcp"
      source_network   = cidr
      destination_port = "22"
      allow            = true
      description      = "SSH"
    }],
    [for cidr in concat(var.allowed_source_cidrs, local.gslb_health_check_cidrs) : {
      protocol         = "tcp"
      source_network   = cidr
      destination_port = "443"
      allow            = true
      description      = "Ingress"
    }],
    local.common_tail_rules,
  )
}
