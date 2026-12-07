#!/bin/sh
# Fetches the unredacted Terraform output for a GitHub Actions run from the private plan-output bucket
# (organisation-security). Uses your own AWS credentials; needs AdministratorAccess (SSO) in
# organisation-security, e.g. AWS_PROFILE=<your organisation-security admin profile>.
#
# Usage: get-unredacted-output.sh <run_id> [attempt (default 1)] [root]
#   root: management-account | organisation-security | identity. If omitted, the run is found by listing the bucket.
# The run ID is the number in the Actions run URL (.../actions/runs/<run_id>). Output goes to stdout.
set -eu

bucket="moj-aws-root-account-plan-output"

if [ $# -lt 1 ] || [ $# -gt 3 ]; then
  sed -n '2,8s/^# \{0,1\}//p' "$0" >&2
  exit 2
fi

run_id="$1"
attempt="${2:-1}"
root="${3:-}"

case "$run_id$attempt" in
  *[!0-9]*) echo "run_id and attempt must be numbers" >&2; exit 2 ;;
esac

name="${run_id}-${attempt}.txt"

if [ -n "$root" ]; then
  keys=$(aws s3 ls "s3://${bucket}/${root}/" --recursive | awk '{print $4}' | grep "/${name}\$" || true)
else
  keys=$(aws s3 ls "s3://${bucket}/" --recursive | awk '{print $4}' | grep "/${name}\$" || true)
fi

if [ -z "$keys" ]; then
  echo "No output found for run ${run_id} attempt ${attempt}${root:+ in ${root}} (objects expire after 30 days)." >&2
  exit 1
fi

for key in $keys; do
  echo "==> s3://${bucket}/${key}" >&2
  aws s3 cp "s3://${bucket}/${key}" -
done
