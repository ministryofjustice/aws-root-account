# Organisation identity

This Terraform root manages organisation IAM Identity Center in the
**management account, eu-west-2**. The migration changes Terraform ownership,
not the AWS account hosting Identity Center.

## Completed stages

1. **Dependencies:** published account and organisation dependencies from
   management-account and added the identity remote-state reader.
2. **QuickSight groups:** transferred the three Analytical Platform Identity
   Store groups to identity state without changing their AWS resources.
   Group memberships remain managed separately by the Analytical Platform
   Control Panel.
3. **Administration IAM:** transferred six roles, five policies and twelve
   attachments, preserving their AWS identities and policies.
4. **Permission sets and assignments:** transferred 20 permission sets,
   45 policy attachments and 957 account assignments, preserving their
   identifiers and assignment keys.
5. **SCIM, monitoring and periodic sync:** transferred 37 managed resources,
   including the existing Chatbot random suffix and periodic-sync cursor.
   The SCIM Slack notifications still receive alerts from the SCP topic in
   management-account.
6. **Auth0:** transferred seven Auth0 resources and four supporting secrets,
   preserving the module's provider configuration and existing state.

Stages 1 to 6 have been applied locally to the shared state. Their code changes
must remain together on this branch until it is merged. Both Terraform roots
had clean plans after Stage 6.

The identity runner needs permission to read the full management state
snapshot, which contains sensitive data. Secret values are not exported as
outputs.

Accounts, OUs, SCPs and SCP alerting remain in management-account.

## Local cutover procedure

Terraform commands run locally but update the shared S3-backed states. Keep
automation and other state writers paused. S3 bucket versioning retains earlier
state versions; recovery must account for partially completed imports before
restoring state. The temporary migration `removed` blocks have been deleted, so
restoring an earlier management state can produce destructive plans; reconcile
ownership before applying.

For state transfers, prepare private local copies of both state snapshots and
move the intended resources between them. Check that their attributes and
unrelated state are unchanged, and plan both configurations against the copied
states. Stop for any creates, updates, replacements, destroys or unrelated
changes. Confirm neither shared state has changed before pushing the reviewed
copies, then verify ownership and require clean live plans in both roots.

The two state pushes are not atomic; keep other state writers paused throughout.
Never commit saved plans or state snapshots; they can contain sensitive data.

Push the branch and use its CI plans for final verification.
Keep **apply workflows disabled until after merge**: workflows running the old
main-branch configuration against migrated state could recreate or destroy
resources. Once merged, review clean plans against the merged configuration
before re-enabling applies.
