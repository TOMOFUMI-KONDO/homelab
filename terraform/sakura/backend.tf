terraform {
  # The bucket is created by hand because it cannot live in the state it stores. See terraform/README.md.
  # Sakura Object Storage speaks the S3 API, but none of the AWS account, region or checksum APIs.
  backend "s3" {
    bucket = "tomokon-homelab-sakura-tfstate"
    key    = "sakura/terraform.tfstate"
    region = "jp-north-1"

    endpoints = {
      s3 = "https://s3.isk01.sakurastorage.jp"
    }

    use_path_style              = true
    skip_credentials_validation = true
    skip_region_validation      = true
    skip_requesting_account_id  = true
    skip_metadata_api_check     = true
    skip_s3_checksum            = true
  }
}
