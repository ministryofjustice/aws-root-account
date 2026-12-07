# Cortex Cloud member-account access

This module deploys the AWS side of the Cortex Cloud (Palo Alto Networks)
integration as one service-managed StackSet, `CortexCloudMemberAccountAccess`,
from the organisation-security account (StackSets delegated administrator).
It is our own Terraform, not the vendor's one-click CloudFormation.

Cortex can only see accounts in the OUs you list in
`local.cortex_target_ou_paths` in `organisation-security/terraform/locals.tf`.
The list is empty by default, so merging this code deploys nothing except an
empty Secrets Manager secret in each root.

## What it creates

In every account under the listed OUs, in `eu-west-2` only (IAM is global):

- `CortexPlatformRole`, assumable only by the Palo Alto role in
  `identifiers.OutpostRoleArn` with our ExternalID. Attached policies:
  - AWS managed `job-function/ViewOnlyAccess` and `SecurityAudit`;
  - `Cortex-DISCOVERY-Policy`: 151 read-only metadata actions
    (`policies/cortex-discovery.json`);
  - `Cortex-ADS-Policy`: agentless disk scanning. Snapshot and AMI writes are
    limited to resources tagged `managed_by=paloaltonetworks`; KMS grants are
    limited to EC2.
- `CortexPlatformScannerRole` (only if registry/serverless scanning is
  enabled): ECR image reads and Lambda code reads, nothing else.

Accounts that join a listed OU later are enrolled automatically. Accounts that
leave, or OUs removed from the list, have the roles deleted.

The StackSet name is distinct from the XSIAM `CortexXDRCloudAppStackSet`
(`cloudformation-cortex.tf`), which this does not touch.

## What is deliberately left out

Compared with the vendor template
`connectors_aws_cf-d922867cb8ff46449c0dae1d4d7f3f83-1796133266.yml`
(generated 1 December 2026, SHA-256
`68c5c071651f1fe68a626e6e885b6170ccb7f0d033427fd2163bec9a5f9a8967`, modules
ADS 1.1.12, DISCOVERY 1.2.0, BASE 1.7.0, OUTPOST_SCANNER 1.3.6,
REGISTRY 1.0.8, SERVERLESS 1.2.6):

| Vendor template | Here | Why |
| --- | --- | --- |
| `ReadOnlyAccess` on both roles | `ViewOnlyAccess` + `SecurityAudit` | Wiz parity: no S3 object, DynamoDB item or log event reads |
| `AmazonSQSReadOnlyAccess`, `AmazonMemoryDBReadOnlyAccess` | not attached | Wiz parity; metadata is covered by `SecurityAudit` and discovery |
| `AWSOrganizationsReadOnlyAccess` on members | management-account role only | Members do not enumerate the organisation |
| `athena:GetNamedQuery` | removed | Returns saved query text; Wiz does not have it |
| Lambda, custom resource, nested StackSet in the management account | none | Registration is done by hand in the Cortex console |
| Vendor default ExternalID, shared by both roles | our own UUID, optional second UUID for the scanner role | The default was posted in Slack |
| Role and policy names with a tenant suffix | fixed names | The suffix embeds an account ID |

The ADS statements and scanner inline policies are statement-for-statement the
vendor's, with Palo Alto account IDs passed as NoEcho stack parameters instead
of literals. This was checked by rendering the template and comparing it with
the vendor file (equal apart from the parameterised IDs).

The vendor file is not committed. Palo Alto generates it per tenant and it
contains Palo Alto account IDs, a default ExternalID and a signed upload URL.
Its checksum and module versions are recorded in `locals.tf`. When Palo Alto
sends a new template, diff it against that version and update the policies here
by hand.

## Configuration

### Which OUs Cortex can see

In `organisation-security/terraform/locals.tf`:

```hcl
cortex_target_ou_paths = [
  "Platforms & Architecture/Modernisation Platform",
]
```

- Each entry is an OU name path from the root, one to three levels deep,
  separated by `/`. Names must match the OU names exactly.
- Each entry includes all OUs and accounts below it.
- Names are resolved to OU IDs when Terraform plans, so no IDs are committed.
  A misspelt or missing name fails the plan.
- `cortex_blocked_ou_paths` (default `["OPG"]`) can never be targeted, directly
  or through a child path. Remove an entry only once it is approved.
- An empty list deploys nothing.

### Other switches

| Local | Root | Default | Effect |
| --- | --- | --- | --- |
| `cortex_registry_serverless_scanning_enabled` | organisation-security | `false` | Adds `CortexPlatformScannerRole` |
| `cortex_management_account_role_enabled` | management-account | `false` | Adds `CortexPlatformRole` in the management account (discovery and organisation read only, no disk scanning) |

The management-account role stays off until Palo Alto confirms whether the
registration role has to be in the management account (open question Q8).

### Secret format

Both roots read a Secrets Manager secret named `cortex_cloud_connector`,
populated by hand (not by Terraform). Use the same value in both accounts:

```json
{
  "external_id": "<UUID you generate>",
  "outpost_role_arn": "<identifiers.OutpostRoleArn>",
  "outpost_account_id": "<identifiers.OutpostAccountId>",
  "kms_account_ads": "<identifiers.KmsAccountADS>",
  "scanner_role_arns": ["<identifiers.ScannerRoleArn entries>"]
}
```

Optional keys: `scanner_external_id` (separate UUID for the scanner role, if
Cortex supports it), `platform_role_name` and `scanner_role_name` (only if
Palo Alto insists on non-default names). The angle-bracket values are
placeholders.

## Runbook

### Before you start

1. You need:
   - the Cortex setup JSON from Palo Alto
     (`Cortex_AWS_Setup_<account>_<date>.json`). Only its `identifiers` block
     is used. Do not use the IDs in the governance docx; one of them does not
     match the template.
   - Cortex console access with rights to add an AWS data source.
   - Credentials that can write secrets in organisation-security (and in the
     management account if that role is enabled).
2. Pick the pilot OU path(s). Start with one non-production OU you own.
3. Check the template date. The callback URL in the 1 December template
   expires on Tuesday 8 December 2026 at 13:54 UTC. This deployment does not
   use the callback, so it may not matter, but Palo Alto has not confirmed
   that. If it has lapsed, ask Palo Alto (ext-Cortex channel) to regenerate
   it. Then compare the new `identifiers` block and template with the
   recorded checksum and versions, and update this module if anything
   changed.

### Step 1: merge the code with nothing enabled

1. Merge this pull request with `cortex_target_ou_paths = []` and
   `cortex_management_account_role_enabled = false`.
2. Apply organisation-security, then management-account, through the usual
   pipeline. Each plan should only add the empty `cortex_cloud_connector`
   secret (plus the plan-role read permission in organisation-security).

### Step 2: fill in the secret

1. Generate the ExternalID locally: `uuidgen | tr 'A-Z' 'a-z'`.
2. Write the secret JSON (format above) to a file outside any Git checkout.
3. Store it in organisation-security:

   ```shell
   aws secretsmanager put-secret-value \
     --secret-id cortex_cloud_connector \
     --secret-string file://connector.json
   ```

4. If you will enable the management-account role, run the same command in
   the management account.
5. Delete the local file. Never post the ExternalID in Slack, Teams or email.

### Step 3: open the pilot OU

1. In a new pull request, add the pilot path(s) to `cortex_target_ou_paths`.
2. Review the organisation-security plan. Expect one
   `aws_cloudformation_stack_set` and one `aws_cloudformation_stack_set_instance`
   per path, keyed by the OU path. Check that the template has only IAM roles
   and managed policies, and that no other root changes.
3. Merge and apply. The pilot rollout does one account at a time and stops at
   the first failure.

### Step 4: register in the Cortex console

1. Open Settings, Data Sources, add AWS, and choose manual onboarding (the
   `manual_details` route, no CloudFormation, no Lambda).
2. Enter:
   - `role_arn`: `arn:aws:iam::<account>:role/CortexPlatformRole`;
   - `external_id`: the UUID from Step 2;
   - `outpost_scanner_role_arn`: only if the scanner role is enabled;
   - `organization_id`, `account_id`, `account_name`: see below.
3. Scope:
   - Organisation scope expects the management account as the registration
     account (per the Cortex AWS onboarding docs). That needs
     `cortex_management_account_role_enabled = true`, applied in the
     management-account root, with `account_id` set to the management account
     and `organization_id` set to the root ID (`r-...`, to be confirmed by
     Palo Alto).
   - Without that role, register each pilot account at account scope instead,
     using that account's ID and role ARN.
4. Record the onboarding date and scope with the pilot notes.

### Step 5: verify

1. StackSet health (organisation-security):

   ```shell
   aws cloudformation list-stack-instances \
     --stack-set-name CortexCloudMemberAccountAccess \
     --call-as DELEGATED_ADMIN
   ```

   Every instance should be `CURRENT` with status `SUCCEEDED`.
2. Role present in a pilot account:
   `aws iam get-role --role-name CortexPlatformRole` and
   `aws iam list-attached-role-policies --role-name CortexPlatformRole`.
   You should see ViewOnlyAccess, SecurityAudit, Cortex-DISCOVERY-Policy and
   Cortex-ADS-Policy, and no ReadOnlyAccess.
3. Role absent outside the pilot: the same `get-role` in an account outside
   the listed OUs returns `NoSuchEntity`.
4. Cortex sees the assets: the data source shows healthy in the console and
   lists any missing permissions. Write down each one.
5. Compare with Wiz for the same accounts: counts of EC2 instances, S3 buckets,
   IAM roles, Lambda functions, RDS instances and findings in Cortex inventory
   versus Wiz. Narrower permissions fail quietly (assets or checks just do not
   appear), so a gap here is the signal. Decide per gap whether to add a
   permission or accept it.
6. CloudTrail in a pilot account: `AssumeRole` on `CortexPlatformRole` comes
   only from the Palo Alto role, with no failed attempts.
7. Disk scanning clean-up: snapshots and AMIs tagged
   `managed_by=paloaltonetworks` appear during scans and are gone within about
   12 hours:

   ```shell
   aws resourcegroupstaggingapi get-resources \
     --tag-filters Key=managed_by,Values=paloaltonetworks
   ```

8. No Cortex notifications reach account owners or engineers.
9. Run the pilot for five working days before adding OUs.

### Rollback and hard stop

1. Fastest: delete or disable the AWS data source in the Cortex console. Palo
   Alto stops using the roles; the roles stay.
2. Remove access from one OU: delete its path from `cortex_target_ou_paths`
   and apply. The roles are deleted from that OU's accounts.
3. Remove access everywhere: set `cortex_target_ou_paths = []` and apply. The
   stack instances and the StackSet are destroyed. Set
   `cortex_management_account_role_enabled = false` and apply the
   management-account root if it was enabled.
4. If the pipeline is unavailable: do step 1, then in organisation-security
   open CloudFormation, StackSets, `CortexCloudMemberAccountAccess` (as
   delegated administrator) and delete the stack instances for the affected
   OU without retaining stacks. Bring Terraform back in line with a pull
   request afterwards (remove the path, or re-apply). To make the old
   ExternalID useless as well, put a new UUID in the secret and apply once the
   pipeline is back.
5. After any rollback, run the `resourcegroupstaggingapi` command above in the
   affected accounts and delete any left-over `managed_by=paloaltonetworks`
   snapshots or AMIs.

## Local verification

From this module directory:

```shell
terraform init -backend=false
terraform validate
terraform test
```

The tests use a mocked AWS provider, so they need no credentials and create
nothing. They cover OU path resolution at one, two and three levels, blocked
OUs, the Wiz-parity managed policies, the absence of ReadOnlyAccess,
`athena:GetNamedQuery`, Lambdas and 12-digit literals in the template, the
optional scanner role, and invalid inputs. The rendered template is about
12 KB, well under the 51,200-byte inline limit.

Local tests are not a substitute for an authenticated plan, IAM policy review
or a working Cortex connector.
