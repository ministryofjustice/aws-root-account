# Resolve OU name paths to OU IDs at plan time, one level at a time, so no OU IDs
# are committed. A misspelt or missing OU name fails the plan.
data "aws_organizations_organizational_unit" "cortex_level1" {
  for_each = local.cortex_ou_level1

  parent_id = var.cortex_organization_root_id
  name      = each.key
}

data "aws_organizations_organizational_unit" "cortex_level2" {
  for_each = local.cortex_ou_level2

  parent_id = data.aws_organizations_organizational_unit.cortex_level1[each.value.parent].id
  name      = each.value.name
}

data "aws_organizations_organizational_unit" "cortex_level3" {
  for_each = local.cortex_ou_level3

  parent_id = data.aws_organizations_organizational_unit.cortex_level2[each.value.parent].id
  name      = each.value.name
}

# Accounts and child OUs under each target OU, for the registration role's
# Organizations read policy (resource-level scoping).
data "aws_organizations_organizational_unit_descendant_accounts" "cortex_target" {
  for_each = local.cortex_target_ou_ids

  parent_id = each.value
}

data "aws_organizations_organizational_unit_descendant_organizational_units" "cortex_target" {
  for_each = local.cortex_target_ou_ids

  parent_id = each.value
}
