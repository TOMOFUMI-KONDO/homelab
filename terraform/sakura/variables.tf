variable "allowed_source_cidrs" {
  type        = list(string)
  description = "Source CIDR blocks allowed to reach SSH, the API server and the ingress"
  sensitive   = true

  # A packet filter holds at most 30 rules, and the worker filter spends 2 per CIDR plus 13 fixed rules.
  validation {
    condition = (
      length(var.allowed_source_cidrs) > 0 &&
      length(var.allowed_source_cidrs) <= 8 &&
      alltrue([for cidr in var.allowed_source_cidrs : can(cidrhost(cidr, 0))])
    )
    error_message = "allowed_source_cidrs must list 1 to 8 CIDR blocks such as 203.0.113.10/32."
  }
}

variable "ssh_public_key" {
  type        = string
  description = "SSH public key authorized for the ubuntu user on every node"
}
