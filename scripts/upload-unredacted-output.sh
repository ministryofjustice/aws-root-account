#!/bin/sh
# Uploads unredacted Terraform output to the private plan-output bucket in organisation-security,
# then deletes the local copy. Never prints the file's contents.
#
# Usage: upload-unredacted-output.sh <file> <object key>
#   e.g. upload-unredacted-output.sh "$RUNNER_TEMP/terraform-unredacted.txt" "identity/plan/123-1.txt"
#
# Uses the job's existing AWS credentials (GitHub OIDC role). Until the bucket exists, or if the
# upload is denied, it warns and exits 0 so the plan/apply job is not failed by this step.
# See "Unredacted plan and apply output" in README.md for who can read the bucket.
set -u

bucket="moj-aws-root-account-plan-output"
file="$1"
key="$2"
script_dir=$(cd "$(dirname "$0")" && pwd)

cleanup() { rm -f "$file"; }
trap cleanup EXIT

summary() {
  if [ -n "${GITHUB_STEP_SUMMARY:-}" ]; then
    echo "$1" >> "$GITHUB_STEP_SUMMARY"
  fi
}

if [ ! -s "$file" ]; then
  echo "::warning title=Unredacted output not uploaded::No Terraform output was captured."
  exit 0
fi

# aws cli error text can include account IDs (e.g. AccessDenied messages), so it goes through redaction.
if err=$(aws s3 cp "$file" "s3://${bucket}/${key}" --sse AES256 --content-type "text/plain; charset=utf-8" --only-show-errors 2>&1); then
  echo "Unredacted output uploaded to object key: ${key}"
  summary "### Unredacted Terraform output"
  summary ""
  summary "Stored in the private plan-output bucket (organisation-security account) as \`${key}\` for 30 days. Readable only by organisation-security AdministratorAccess (SSO) users; see README."
  summary ""
  summary "Retrieve with your organisation-security AdministratorAccess SSO profile:"
  summary ""
  summary '```sh'
  summary "aws s3 cp s3://${bucket}/${key} - --profile <sso-profile>"
  summary "# or, from a checkout of this repository:"
  summary "AWS_PROFILE=<sso-profile> scripts/get-unredacted-output.sh ${GITHUB_RUN_ID:-<run_id>} ${GITHUB_RUN_ATTEMPT:-1} ${key%%/*}"
  summary '```'
else
  printf '%s\n' "$err" | "$script_dir/redaction.sh"
  echo "::warning title=Unredacted output not uploaded::Upload to the private plan-output bucket failed (or the bucket does not exist yet). Only the redacted log is available for this run."
fi
exit 0
