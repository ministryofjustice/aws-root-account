resource "aws_ce_cost_category" "service_area" {
  name          = "Service Area"
  rule_version  = "CostCategoryExpression.v1"
  default_value = "Unallocated"

  effective_start = formatdate(
    "YYYY-MM-'01T00:00:00Z'",
    time_rotating.service_area_effective_start.rfc3339
  )

  #
  # Business Unit -> Service Area mappings
  #
  dynamic "rule" {
    for_each = local.service_area_business_unit_mappings

    content {
      type  = "REGULAR"
      value = rule.value

      rule {
        cost_category {
          key           = "Business Unit"
          values        = [rule.key]
          match_options = ["EQUALS"]
        }
      }
    }
  }

  #
  # OCTO Hosting via Resource Tag
  #
  rule {
    type  = "REGULAR"
    value = "Hosting"

    rule {
      and {
        cost_category {
          key           = "Business Unit"
          values        = ["OCTO"]
          match_options = ["EQUALS"]
        }
      }

      and {
        tags {
          key           = "service-area"
          values        = ["Hosting", "hosting"]
          match_options = ["EQUALS"]
        }
      }
    }
  }

  #
  # OCTO Hosting via Account service-area Tag
  #
  dynamic "rule" {
    for_each = length(local.octo_hosting_account_ids) > 0 ? [true] : []

    content {
      type  = "REGULAR"
      value = "Hosting"

      rule {
        and {
          cost_category {
            key           = "Business Unit"
            values        = ["OCTO"]
            match_options = ["EQUALS"]
          }
        }

        and {
          dimension {
            key           = "LINKED_ACCOUNT"
            values        = local.octo_hosting_account_ids
            match_options = ["EQUALS"]
          }
        }
      }
    }
  }

  #
  # OCTO Hosting via Account Name
  #
  rule {
    type  = "REGULAR"
    value = "Hosting"

    rule {
      and {
        cost_category {
          key           = "Business Unit"
          values        = ["OCTO"]
          match_options = ["EQUALS"]
        }
      }

      and {
        dimension {
          key           = "LINKED_ACCOUNT_NAME"
          values        = local.octo_hosting_account_names
          match_options = ["EQUALS"]
        }
      }
    }
  }

  #
  # OCTO fallback
  #
  rule {
    type  = "REGULAR"
    value = "OCTO Service Areas"

    rule {
      cost_category {
        key           = "Business Unit"
        values        = ["OCTO"]
        match_options = ["EQUALS"]
      }
    }
  }
}

resource "time_rotating" "service_area_effective_start" {
  rotation_days = 300
}
