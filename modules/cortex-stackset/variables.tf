variable "cortex_organization_root_id" {
  type        = string
  description = "Organisation root ID (r-...). OU paths are resolved from here."
  validation {
    condition     = can(regex("^r-[a-z0-9]{4,32}$", var.cortex_organization_root_id))
    error_message = "Supply the organisation root ID (r-...)."
  }
}

variable "cortex_organization_root_arn" {
  type        = string
  description = "Organisation root ARN. Used to scope the registration role's Organizations read policy."
  validation {
    condition     = can(regex("^arn:aws:organizations::[0-9]{12}:root/o-[a-z0-9]{10,32}/r-[a-z0-9]{4,32}$", var.cortex_organization_root_arn))
    error_message = "Supply the organisation root ARN (arn:aws:organizations::...:root/o-.../r-...)."
  }
}

variable "cortex_target_ou_paths" {
  type        = list(string)
  description = "OU name paths to deploy to, e.g. \"Platforms & Architecture/Modernisation Platform\". Up to three levels below the root. Each path includes its descendant OUs."
  validation {
    condition = alltrue([
      for path in var.cortex_target_ou_paths :
      length(split("/", path)) <= 3 && alltrue([for name in split("/", path) : length(trimspace(name)) > 0])
    ])
    error_message = "Each OU path must be one to three non-empty OU names separated by \"/\"."
  }
  validation {
    condition = length(distinct([
      for path in var.cortex_target_ou_paths : lower(join("/", [for name in split("/", path) : trimspace(name)]))
    ])) == length(var.cortex_target_ou_paths)
    error_message = "OU paths must be unique."
  }
  validation {
    condition = alltrue(flatten([
      for a in var.cortex_target_ou_paths : [
        for b in var.cortex_target_ou_paths :
        !startswith(lower(join("/", [for name in split("/", a) : trimspace(name)])), "${lower(join("/", [for name in split("/", b) : trimspace(name)]))}/")
      ]
    ]))
    error_message = "OU paths must not overlap: list either an OU or OUs below it, not both. Each target already includes everything below it."
  }
}

variable "cortex_blocked_ou_paths" {
  type        = list(string)
  default     = []
  description = "OU name paths that must never be reached: targets equal to, below or above these fail (e.g. OPG until its approval)."
}

variable "cortex_registration_org_wide_read" {
  type        = bool
  default     = false
  description = "Let the registration role read every OU and account except those in cortex_blocked_ou_paths, using wildcard ARNs and an explicit Deny, instead of listing each target OU and account. Needed when most of the organisation is targeted: the listed ARNs would exceed the IAM inline policy size limit. Blocked paths must then be top-level OUs."
}

variable "cortex_external_id" {
  type        = string
  sensitive   = true
  description = "ExternalID we generate and enter in the Cortex onboarding wizard. Not an AWS credential."
  validation {
    condition     = can(regex("^[0-9a-fA-F]{8}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{12}$", var.cortex_external_id))
    error_message = "Use a UUID (36 characters) generated for this connector, not the vendor template default."
  }
}

variable "cortex_outpost_role_arn" {
  type        = string
  description = "identifiers.OutpostRoleArn from the Cortex setup JSON: the Palo Alto role that assumes CortexPlatformRole."
  validation {
    condition     = can(regex("^arn:aws:iam::[0-9]{12}:role/.+$", var.cortex_outpost_role_arn))
    error_message = "Supply identifiers.OutpostRoleArn from the Cortex setup JSON."
  }
}

variable "cortex_outpost_account_id" {
  type        = string
  sensitive   = true
  description = "identifiers.OutpostAccountId: the Palo Alto account that scan snapshots are shared with."
  validation {
    condition     = can(regex("^[0-9]{12}$", var.cortex_outpost_account_id))
    error_message = "Supply the 12-digit identifiers.OutpostAccountId."
  }
}

variable "cortex_kms_account_ads" {
  type        = string
  sensitive   = true
  description = "identifiers.KmsAccountADS: the Palo Alto account that owns the disk-scanning KMS keys."
  validation {
    condition     = can(regex("^[0-9]{12}$", var.cortex_kms_account_ads))
    error_message = "Supply the 12-digit identifiers.KmsAccountADS."
  }
}

variable "cortex_registry_serverless_scanning_enabled" {
  type        = bool
  default     = false
  description = "Create CortexPlatformScannerRole (ECR image and Lambda code reads only) for registry and serverless scanning."
}

variable "cortex_scanner_role_arns" {
  type        = list(string)
  default     = []
  description = "identifiers.ScannerRoleArn from the Cortex setup JSON. Required when registry/serverless scanning is enabled."
  validation {
    condition     = alltrue([for arn in var.cortex_scanner_role_arns : can(regex("^arn:aws:iam::[0-9]{12}:role/.+$", arn))])
    error_message = "Each scanner role ARN must be an IAM role ARN."
  }
}

variable "cortex_platform_role_name" {
  type        = string
  default     = "CortexPlatformRole"
  description = "Name of the role Cortex assumes in each account. Must match the role_arn entered in Cortex."
  validation {
    condition     = can(regex("^[-_a-zA-Z0-9]{1,64}$", var.cortex_platform_role_name))
    error_message = "Role names use letters, digits, - and _ (max 64)."
  }
}

variable "cortex_scanner_role_name" {
  type        = string
  default     = "CortexPlatformScannerRole"
  description = "Name of the scanner role in each account. Must match outpost_scanner_role_arn entered in Cortex."
  validation {
    condition     = can(regex("^[-_a-zA-Z0-9]{1,64}$", var.cortex_scanner_role_name))
    error_message = "Role names use letters, digits, - and _ (max 64)."
  }
}

variable "cortex_stackset_name" {
  type        = string
  default     = "CortexCloudMemberAccountAccess"
  description = "Name of the central StackSet. Distinct from the XSIAM CortexXDRCloudAppStackSet."
}

variable "cortex_deployment_region" {
  type        = string
  default     = "eu-west-2"
  description = "Single target stack region; IAM roles and policies are global."
}

variable "cortex_tags" {
  type        = map(string)
  default     = {}
  description = "Tags applied to the central StackSet."
}

variable "cortex_retain_on_account_removal" {
  type        = bool
  default     = false
  description = "Retain member stacks when an account leaves the targeted OU scope."
}

variable "cortex_retain_on_target_destroy" {
  type        = bool
  default     = false
  description = "Retain member stacks when Terraform destroys an OU deployment target."
}

variable "cortex_failure_tolerance_count" {
  type        = number
  default     = 0
  description = "Number of account failures tolerated before stopping the rollout; zero for the pilot."
  validation {
    condition     = var.cortex_failure_tolerance_count >= 0 && floor(var.cortex_failure_tolerance_count) == var.cortex_failure_tolerance_count
    error_message = "Failure tolerance must be a non-negative integer."
  }
}

variable "cortex_max_concurrent_count" {
  type        = number
  default     = 1
  description = "Maximum number of accounts processed concurrently; one for the pilot."
  validation {
    condition     = var.cortex_max_concurrent_count >= 1 && floor(var.cortex_max_concurrent_count) == var.cortex_max_concurrent_count
    error_message = "Concurrency must be a positive integer."
  }
}

variable "cortex_concurrency_mode" {
  type        = string
  default     = "STRICT_FAILURE_TOLERANCE"
  description = "Stack instance deployment concurrency mode."
  validation {
    condition     = contains(["STRICT_FAILURE_TOLERANCE", "SOFT_FAILURE_TOLERANCE"], var.cortex_concurrency_mode)
    error_message = "Use STRICT_FAILURE_TOLERANCE or SOFT_FAILURE_TOLERANCE."
  }
}
