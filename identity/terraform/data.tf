data "terraform_remote_state" "management_account" {
  backend = "s3"
  config = {
    bucket = "moj-aws-root-account-terraform-state"
    region = "eu-west-2"
    key    = "management-account/terraform.tfstate"
  }
}

data "aws_caller_identity" "current" {}

data "aws_organizations_organization" "root" {}

locals {
  accounts                        = data.terraform_remote_state.management_account.outputs.identity_center_dependencies.accounts
  modernisation_platform_accounts = data.terraform_remote_state.management_account.outputs.identity_center_dependencies.modernisation_platform_accounts
}
