variable "allowed_source_cidrs" {
  type        = list(string)
  description = "Source CIDR blocks allowed to reach the public cluster endpoint"
  sensitive   = true

  validation {
    condition     = length(var.allowed_source_cidrs) > 0 && alltrue([for cidr in var.allowed_source_cidrs : can(cidrhost(cidr, 0))])
    error_message = "allowed_source_cidrs must list one or more CIDR blocks such as 203.0.113.10/32."
  }
}
