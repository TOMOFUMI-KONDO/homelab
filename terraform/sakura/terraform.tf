terraform {
  required_version = "~> 1.17"

  required_providers {
    sakura = {
      source  = "sacloud/sakura"
      version = "~> 3.16"
    }
  }
}
