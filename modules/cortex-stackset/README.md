# Cortex Cloud member-account access

This module deploys the AWS side of the Cortex Cloud (Palo Alto Networks)
integration as one service-managed StackSet, `CortexCloudMemberAccountAccess`,
from the organisation-security account (StackSets delegated administrator).
It is our own Terraform, not the vendor's one-click CloudFormation.

Cortex can only see accounts in the OUs you list in
`local.cortex_target_ou_paths` in `organisation-security/terraform/locals.tf`.
The pilot list is `["Technology Services"]`. Nothing is deployed until
`cortex_member_access_enabled` (and, for registration,
`cortex_registration_role_enabled`) is set to true; until then merging this
code only adds an empty Secrets Manager secret in organisation-security.

Cortex is registered at organisation scope from organisation-security, not the
management account. organisation-security gets its own `CortexPlatformRole`
(native Terraform, see "Registration role" below). The management-account root
is not changed.

## What it creates

In every account under the listed OUs, in `eu-west-2` only (IAM is global):

- `CortexPlatformRole`, assumable only by the Palo Alto role in
  `identifiers.OutpostRoleArn` with our ExternalID. Attached policies:
  - AWS managed `job-function/ViewOnlyAccess` and `SecurityAudit`;
  - `Cortex-DISCOVERY-Policy`: the vendor's 151 read-only metadata actions;
  - `Cortex-ADS-Policy`: agentless disk scanning. Snapshot and AMI writes are
    limited to resources tagged `managed_by=paloaltonetworks`; KMS grants are
    limited to EC2.
- `CortexPlatformScannerRole` (only if registry/serverless scanning is
  enabled): ECR image reads and Lambda code reads, nothing else.

Accounts that join a listed OU later are enrolled automatically. Accounts that
leave, or OUs removed from the list, have the roles deleted.

The StackSet name is distinct from the XSIAM `CortexXDRCloudAppStackSet`
(`cloudformation-cortex.tf`), which this does not touch.

## Vendor Defaults

The member-account StackSet is based on Palo Alto's onboarding template
`connectors_aws_cf-d922867cb8ff46449c0dae1d4d7f3f83-1796133266.yml`
(generated 1 December 2026; SHA-256
`68c5c071651f1fe68a626e6e885b6170ccb7f0d033427fd2163bec9a5f9a8967`; modules
ADS 1.1.12, BASE 1.7.0, DISCOVERY 1.2.0, OUTPOST_SCANNER 1.3.6,
REGISTRY 1.0.8, SERVERLESS 1.2.6). Unlike Wiz, Palo Alto generates the file
per tenant and sends it privately: there is no public URL, and the file holds
Palo Alto account IDs, a default ExternalID and a signed upload URL. So the
vendor file itself is not committed.

Instead, `cortex-aws-member.sanitised.json` is the member-account template
from that file (the StackSet `TemplateBody`), byte-for-byte except that
identifiers are replaced by fixed placeholders (`<PANW_SCANNER_ACCOUNT_ID>`,
`<TENANT_ID>`; the outpost and KMS accounts are already parameters there). Its
SHA-256 is pinned in `cortex_reference_sha256` in `locals.tf`. It is not
deployed; it makes the HCL verifiable. Plans fail if:

- the committed reference no longer matches that checksum;
- the reference contains a 12-digit number, URL, signature or UUID;
- the HCL `cortex_member_template` in `locals.tf` does not decode to the same
  JSON as the reference with `cortex_template_overrides` applied.

MegaLinter's JSON formatting is disabled for the reference and the rendered
snapshots so their bytes stay unchanged.

`cortex_template_overrides` lists every deliberate difference from the
vendor template:

| Vendor template | Here | Why |
| --- | --- | --- |
| `ReadOnlyAccess`, `AmazonMemoryDBReadOnlyAccess`, `AmazonSQSReadOnlyAccess`, `AWSOrganizationsReadOnlyAccess` on the platform role | `ViewOnlyAccess` (plus the vendor's `SecurityAudit`) | Wiz parity (D-64): no S3 object, DynamoDB item or log event reads |
| `athena:GetNamedQuery` in discovery | removed | Returns saved query text; Wiz does not have it |
| `ReadOnlyAccess` on the scanner role | removed | ECR and Lambda reads only |
| Scanner role always created | only with `cortex_registry_serverless_scanning_enabled` | Off for the pilot |
| Literal Palo Alto scanner role ARNs | `ScannerRoleArns` parameter from Secrets Manager | No vendor IDs in code |
| Tenant suffix on role and policy names | fixed names | The suffix embeds an ID |
| Whole template substituted by the outer stack's `Fn::Sub` | one `Fn::Sub` per string, parameters from Secrets Manager | The member template is deployed directly |
| `CopySnapshotSuffix` parameter, fixed to `${*}` | `${!*}` inside `Fn::Sub` | Same rendered value, one parameter fewer |
| Outer stack: management-account roles and policies, StackSet resource, callback Lambda, its role and custom resource | not deployed | Registration is from organisation-security, by hand in the Cortex console |

Everything else (the ADS statements, the remaining discovery actions, trust
policies, scanner inline policies, empty `Tags`, `DependsOn` and the
`CORTEXXDRARN` output) is the vendor's.

To update when Palo Alto sends a new template, save it outside the repository
and run, from this module directory:

```shell
python3 -I -B upstream-check/sanitise.py /path/to/new-template.yml
```

It sanitises the new file the same way, refuses to continue if any
identifier or URL is left, prints the new vendor and reference SHA-256 values,
module versions and outer-stack resources, and shows a diff against the
committed reference. Review the diff (particularly IAM policy changes). Then
rerun with `--write`, update `cortex_vendor_template_sha256`,
`cortex_vendor_module_versions` and `cortex_reference_sha256` in `locals.tf`,
update `cortex_template_overrides` if a difference is deliberate, and edit the
HCL `cortex_member_template` until the plan precondition passes. Update the
rendered snapshots in `tests/` and rerun the tests in this directory and in
`upstream-check/`.

## Configuration

### Which OUs Cortex can see

In `organisation-security/terraform/locals.tf`:

```hcl
cortex_target_ou_paths       = ["Technology Services"]
cortex_member_access_enabled = false # true once the secret has a value
```

A nested OU is written as a path, for example
`"Platforms & Architecture/Modernisation Platform"`.

- Each entry is an OU name path from the root, one to three levels deep,
  separated by `/`. Names must match the OU names exactly.
- Each entry includes all OUs and accounts below it, so entries must not
  overlap: list an OU or OUs below it, not both.
- Names are resolved to OU IDs when Terraform plans, so no IDs are committed.
  A misspelt or missing name fails the plan.
- `cortex_blocked_ou_paths` (default `["OPG"]`) can never be reached. A target
  equal to, below or above a blocked path fails the plan (a parent target
  would deploy into the blocked OU). Remove an entry only once it is approved.
- Stack instances are keyed by the resolved OU ID, so if a name path ever
  resolves to a different OU, the plan replaces the instance.
- An empty list, or `cortex_member_access_enabled = false`, deploys nothing.

### Other switches

| Local | Root | Default | Effect |
| --- | --- | --- | --- |
| `cortex_registry_serverless_scanning_enabled` | organisation-security | `false` | Adds `CortexPlatformScannerRole` |
| `cortex_member_access_enabled` | organisation-security | `false` | Deploys the StackSet to the target OUs |
| `cortex_registration_role_enabled` | organisation-security | `false` | Adds the registration role in organisation-security (needs member access enabled) |

### Registration role

`cortex_registration_role_enabled = true` creates `CortexPlatformRole` in
organisation-security itself (`iam-roles.tf`, terraform-aws-modules/iam
`iam-role`). It has the same trust as the member roles (Palo Alto outpost role
plus our ExternalID) and one inline policy: AWS Organizations read, scoped
to the target OUs as far as IAM allows. A delegated administrator has
Organizations read access (see
<https://docs.aws.amazon.com/organizations/latest/userguide/orgs_integrate_delegated_admin.html>).

It has no `ViewOnlyAccess`, `SecurityAudit` or discovery policy, so Cortex
cannot read organisation-security's own resources (they are outside the
pilot). Registration only needs to assume the role and read the organisation
structure. If Cortex reports the missing permissions as a warning for this
account, that is expected. If registration itself fails because of them, add
only what it names. It has no disk scanning, no scanner role and no Lambda.

The policy is built in this module (`cortex_registration_org_policy_json`)
from the same `cortex_target_ou_paths`, using data sources, so no IDs are
committed. Resource types are from the Service Authorization Reference for
AWS Organizations
(<https://docs.aws.amazon.com/service-authorization/latest/reference/list_awsorganizations.html>):

| Actions | Resources | What Cortex can see |
| --- | --- | --- |
| `DescribeOrganization`, `ListAccounts`, `ListRoots` | `*` (these actions cannot be scoped) | The organisation ID and management account, the root, and the ID, name, email and status of every account in the organisation |
| `ListChildren`, `ListOrganizationalUnitsForParent` | root, ancestor OUs of nested targets, target OUs and their child OUs | The OUs on the way down from the root (needed to reach the target OU), and what is inside the target OUs |
| `DescribeOrganizationalUnit`, `ListAccountsForParent`, `ListParents`, `ListPoliciesForTarget`, `ListTagsForResource` | target OUs and their child OUs | Details, accounts, tags and attached SCPs of the target OUs only |
| `DescribeAccount`, `ListParents`, `ListPoliciesForTarget`, `ListTagsForResource` | accounts in the target OUs | Details, tags and attached SCPs of those accounts only |

So Cortex can still list every account in the organisation through
`ListAccounts`, but it can only assume a role in the target OU accounts, so
it cannot read anything inside the others. `ListAccounts` is kept because
organisation onboarding is likely to use it (INFERRED; the Cortex docs only
name `AWSOrganizationsReadOnlyAccess` and `DescribeOrganization`). If
registration works without it, remove it.

Account ARNs are read at plan time, so an account that joins a target OU is
added to this policy on the next apply (the StackSet enrols it straight
away). The policy lists each account ARN, so a large OU could reach the
10,240-character inline policy limit; that is not a concern for Technology
Services (7 accounts).

This assumes Cortex accepts a delegated-administrator account as the
organisation account, as Wiz does. Palo Alto has not confirmed this (open
question Q8), and the Cortex AWS onboarding docs describe the management
account. If the wizard rejects it, see the fallback in Step 4.

organisation-security is in the Organisation Management OU. While the
registration role is enabled, `Organisation Management` is added to the
blocked OU paths, so the StackSet cannot try to create a second
`CortexPlatformRole` in this account. The other accounts in that OU are then
not covered by the StackSet.

### Secret format

organisation-security reads a Secrets Manager secret named
`cortex_cloud_connector`, populated by hand (not by Terraform):

```json
{
  "external_id": "<UUID you generate>",
  "outpost_role_arn": "<identifiers.OutpostRoleArn>",
  "outpost_account_id": "<identifiers.OutpostAccountId>",
  "kms_account_ads": "<identifiers.KmsAccountADS>",
  "scanner_role_arns": ["<identifiers.ScannerRoleArn entries>"]
}
```

Optional keys: `platform_role_name` and `scanner_role_name` (only if Palo
Alto insists on non-default names). Both roles use the same ExternalID, as in
the vendor template. The angle-bracket values are
placeholders.

## Runbook

### Before you start

1. You need:
   - the Cortex setup JSON from Palo Alto
     (`Cortex_AWS_Setup_<account>_<date>.json`). Only its `identifiers` block
     is used. Do not use the IDs in the governance docx; one of them does not
     match the template.
   - Cortex console access with rights to add an AWS data source.
   - Credentials that can write secrets in organisation-security.
2. Pick the pilot OU path(s). Start with one non-production OU you own.
3. Check the template date. The callback URL in the 1 December template
   expires on Tuesday 8 December 2026 at 13:54 UTC. This deployment does not
   use the callback, so it may not matter, but Palo Alto has not confirmed
   that. If it has lapsed, ask Palo Alto (ext-Cortex channel) to regenerate
   it. Then compare the new `identifiers` block and template with the
   recorded checksum and versions, and update this module if anything
   changed.

### Step 1: merge the code with nothing enabled

1. Merge this pull request with `cortex_member_access_enabled = false` and
   `cortex_registration_role_enabled = false`. The target list
   (`["Technology Services"]`) has no effect yet.
2. Apply organisation-security through the usual pipeline. The plan should
   only add the empty `cortex_cloud_connector` secret and the plan-role
   permission to read it. The management-account root is unchanged.

### Step 2: fill in the secret

1. Generate the ExternalID locally: `uuidgen | tr 'A-Z' 'a-z'`.
2. Write the secret JSON (format above) to a file outside any Git checkout.
3. Store it in organisation-security:

   ```shell
   aws secretsmanager put-secret-value \
     --secret-id cortex_cloud_connector \
     --secret-string file://connector.json
   ```

4. Delete the local file. Never post the ExternalID in Slack, Teams or email.

### Step 3: open Technology Services and create the registration role

1. In a new pull request, set `cortex_member_access_enabled = true` and
   `cortex_registration_role_enabled = true`.
2. Review the organisation-security plan. Expect:
   - the registration role with one inline Organizations read policy and no
     managed policy attachments. Check that its OU and account resources are
     only Technology Services and its 7 accounts;
   - one `aws_cloudformation_stack_set`;
   - one `aws_cloudformation_stack_set_instance` per path, keyed by the
     resolved OU ID.

   Check that the template has only IAM roles and managed policies, and that
   no other root changes.
3. Merge and apply. The pilot rollout does one account at a time and stops at
   the first failure.

### Step 4: register in the Cortex console

1. Open Settings, Data Sources, add AWS, and choose manual onboarding (the
   `manual_details` route, no CloudFormation, no Lambda).
2. Enter:
   - scope: organisational unit, selecting only Technology Services;
   - `account_id`: the organisation-security account ID (this is the
     organisation account);
   - `role_arn`: the `cortex_registration_role_arn` output of
     organisation-security;
   - `external_id`: the UUID from Step 2;
   - `organization_id`: the organisation root ID (`r-...`; Palo Alto to
     confirm whether it should be the root ID or the `o-...` ID);
   - `account_name`: a label such as "MoJ AWS Organisation";
   - `outpost_scanner_role_arn`: only if the scanner role is enabled.
3. Cortex should then find the member accounts and assume
   `CortexPlatformRole` in each one that the StackSet has reached. Accounts
   outside the listed OUs have no role, so Cortex cannot read them.
4. Fallback, if the wizard rejects organisation-security because it is not the
   management account, or organisation discovery fails: register each of the
   7 Technology Services accounts at account scope instead, using that
   account's ID and `arn:aws:iam::<account>:role/CortexPlatformRole`. The
   registration role is then not needed; set
   `cortex_registration_role_enabled = false`. Do not create a role in
   the management account without a separate decision. Tell Palo Alto (Q8)
   either way.
5. Record the onboarding date and scope with the pilot notes.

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

### Organisation-wide rollout

`organisation-security` targets every top-level OU except the blocked ones
(`OPG`, and `Organisation Management` while the registration role exists) and
the closed and disabled account OUs. Listing every OU and account ARN would
exceed the IAM inline policy size limit, so it sets
`cortex_registration_org_wide_read = true`: the registration role reads all
OUs and accounts through wildcard ARNs, with an explicit Deny on the blocked
OUs, their child OUs and their accounts. Registry and serverless scanning
(`CortexPlatformScannerRole`, ECR image and Lambda code reads only) is on, as
for Wiz. Rollout runs up to 50 accounts at once
and stops after more than 15 failures, as for Wiz. After apply, add the new
OUs to the Cortex AWS data source scope in the Cortex console.

### Rollback and hard stop

1. Fastest: delete or disable the AWS data source in the Cortex console. Palo
   Alto stops using the roles; the roles stay.
2. Remove access from one OU: delete its path from `cortex_target_ou_paths`
   and apply. The roles are deleted from that OU's accounts.
3. Remove access everywhere: set `cortex_member_access_enabled = false` and
   apply. The registration role, the stack instances and the StackSet are
   destroyed.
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

## Local Verification

From this module directory, using Terraform 1.7 or later for test support:

```shell
terraform init -backend=false
terraform validate
terraform test
python3 -I -B -m unittest discover -s upstream-check/tests -v
```

The Terraform tests use a mocked AWS provider, so they need no credentials and
create nothing. They cover:

- OU path resolution at one, two and three levels, overlapping targets,
  blocked OUs (equal, below and above), and instance keys changing when a
  path resolves to a different OU;
- the rendered template, compared with the committed snapshots
  `tests/rendered-member-template.json` (scanner off) and
  `tests/rendered-member-template-scanner.json` (scanner on), so any template
  change shows as a readable diff;
- stack parameter names, the Wiz-parity managed policies, and the absence of
  ReadOnlyAccess, `athena:GetNamedQuery`, Lambdas and 12-digit literals;
- the registration policy: only DescribeOrganization, ListAccounts and
  ListRoots on `*`, the root used only to walk to the target OU, and OU and
  account reads limited to the target;
- invalid inputs.

The Python tests cover the sanitiser on a synthetic fixture (no real IDs),
its refusal to leave identifiers or URLs, and that the committed reference is
clean and pinned in `locals.tf`. The minified member template is about 11 KB,
well under the 51,200-byte inline limit.

Local tests are not a substitute for an authenticated plan, IAM policy review
or a working Cortex connector.
