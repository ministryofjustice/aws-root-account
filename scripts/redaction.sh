#!/bin/sh
# Redacts identifiers from Terraform output before it reaches the public GitHub Actions log.
# Based on: https://github.com/ministryofjustice/opg-org-infra/blob/main/scripts/redact_output.sh
#
# Reads stdin, writes stdout, line-buffered (sed -u) so plan/apply output streams.
# POSIX ERE only, so it behaves the same with GNU sed (Actions runners) and BSD sed (macOS).
# Test: scripts/test-redaction.sh (fixture in scripts/testdata/).
#
# Order matters:
#   1. emails and UUIDs first, as both can contain 12-digit runs
#   2. AWS Organizations IDs (organisation, OU, root)
#   3. any standalone run of exactly 12 digits (account IDs), including inside ARNs, lists and names
#   4. the original rules (credentials, resource IDs)
#
# Rules that need a non-matching character either side capture it (\1, \3) and loop (:label / t label),
# because a separator consumed by one match can't start the next (e.g. "111111111111,222222222222").

sed -u -E \
    -e 's/[A-Za-z0-9._%+-]+@[A-Za-z0-9-]+(\.[A-Za-z0-9-]+)*\.[A-Za-z]{2,}/<REDACTED_EMAIL>/g' \
    -e ':uuid' \
    -e 's/(^|[^A-Za-z0-9])[0-9A-Fa-f]{8}-[0-9A-Fa-f]{4}-[0-9A-Fa-f]{4}-[0-9A-Fa-f]{4}-[0-9A-Fa-f]{12}([^A-Za-z0-9]|$)/\1<REDACTED_UUID>\2/' \
    -e 't uuid' \
    -e ':org' \
    -e 's/(^|[^A-Za-z0-9_-])o-[a-z0-9]{10,32}([^A-Za-z0-9_-]|$)/\1<REDACTED_ORG_ID>\2/' \
    -e 't org' \
    -e ':ou' \
    -e 's/(^|[^A-Za-z0-9_-])ou-[a-z0-9]{4,32}-[a-z0-9]{8,32}([^A-Za-z0-9_-]|$)/\1<REDACTED_OU_ID>\2/' \
    -e 't ou' \
    -e ':root' \
    -e 's/(^|[^A-Za-z0-9_-])r-[a-z0-9]{4,32}([^A-Za-z0-9_-]|$)/\1<REDACTED_ROOT_ID>\2/' \
    -e 't root' \
    -e ':account' \
    -e 's/(^|[^0-9])[0-9]{12}([^0-9]|$)/\1<REDACTED_ACCOUNT_ID>\2/' \
    -e 't account' \
    -e "s/AWS_SECRET_ACCESS_KEY=.*/AWS_SECRET_ACCESS_KEY=<REDACTED>/g" \
    -e "s/AWS_ACCESS_KEY_ID=.*/AWS_ACCESS_KEY_ID=<REDACTED>/g" \
    -e "s/\$(AWS_SECRET_ACCESS_KEY)=.*/\$(AWS_SECRET_ACCESS_KEY)=<REDACTED>/g" \
    -e "s/\$(AWS_ACCESS_KEY_ID)=.*/\$(AWS_ACCESS_KEY_ID)=<REDACTED>/g" \
    -e "s/\[id=[^]]*\]/\[id=<REDACTED>]/g" \
    -e "s/::[0-9]{12}:/::REDACTED:/g" \
    -e "s/:[0-9]{12}:/:REDACTED:/g" \
    -e "s/\"id\" = \"[0-9]{12}\"/\"id\" = \"<REDACTED>\"/g" \
    -e "s/\"email\" = \"[^\"]*\"/\"email\" = \"<REDACTED>\"/g"
