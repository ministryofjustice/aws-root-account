locals {
  organisation_account_ids = data.terraform_remote_state.management_account.outputs.identity_center_dependencies.organisation_account_ids
  laa_lz_data_locations    = try(jsondecode(data.aws_secretsmanager_secret_version.laa_lz_data_locations_version.secret_string).locations, [])
  laa_lz_data_locations_resources = flatten([
    for location in local.laa_lz_data_locations : [
      "arn:aws:s3:::${location}",
      "arn:aws:s3:::${location}/*"
    ]
  ])

}

# Retrieving LAA Existing Secret

data "aws_secretsmanager_secret" "laa_lz_data_locations" {
  name = "laa-landing-zone-data-locations"
}

data "aws_secretsmanager_secret_version" "laa_lz_data_locations_version" {
  secret_id = data.aws_secretsmanager_secret.laa_lz_data_locations.id
}

