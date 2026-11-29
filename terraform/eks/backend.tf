terraform {
  # The bucket is created by hand because it cannot live in the state it stores. See terraform/README.md.
  backend "s3" {
    bucket       = "tomokon-homelab-tfstate"
    key          = "eks/terraform.tfstate"
    region       = "ap-northeast-1"
    use_lockfile = true
  }
}
