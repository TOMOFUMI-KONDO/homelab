output "ansible_inventory" {
  description = "Ansible inventory of the nodes, written to ansible/inventories/sakura/hosts.yml"
  value = yamlencode({
    k8s = {
      children = {
        control_plane = {
          hosts = {
            (local.control_plane) = {
              ansible_host = sakura_server.node[local.control_plane].ip_address
              private_mac  = sakura_server.node[local.control_plane].network_interface[1].mac_address
            }
          }
        }
        worker = {
          hosts = { for name in local.workers : name => {
            ansible_host = sakura_server.node[name].ip_address
            private_mac  = sakura_server.node[name].network_interface[1].mac_address
          } }
        }
      }
    }
  })
}

output "control_plane_ip" {
  description = "Global IP of the control plane, the target of the kube.sakura.tomokon.net A record"
  value       = sakura_server.node[local.control_plane].ip_address
}

output "ingress_fqdn" {
  description = "FQDN of the ingress GSLB, the target of the *.sakura.tomokon.net CNAME record"
  value       = sakura_gslb.ingress.fqdn
}
