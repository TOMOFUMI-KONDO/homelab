terraform {
  backend "s3" {
    bucket       = "tomokon-homelab-tfstate"
    key          = "github-actions/terraform.tfstate"
    region       = "ap-northeast-1"
    use_lockfile = true
  }
}
