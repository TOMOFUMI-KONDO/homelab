# Answers DNS queries for the ingress with the global IPs of the workers that pass the health check.
# The workers' packet filter restricts who reaches Envoy, since a GSLB has no source IP control.
resource "sakura_gslb" "ingress" {
  name = "${local.name}-ingress"

  health_check = {
    protocol   = "tcp"
    port       = 443
    delay_loop = 10
  }

  server = [for name in local.workers : {
    ip_address = sakura_server.node[name].ip_address
    enabled    = true
  }]
}
