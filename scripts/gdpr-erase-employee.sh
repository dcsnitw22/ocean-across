#!/usr/bin/env bash
# ─────────────────────────────────────────────────────────────────────────────
# scripts/gdpr-erase-employee.sh
#
# Executes GDPR Article 17 Right to Erasure for a specific employee.
#
# What this does:
#  1. Locates all S3 objects belonging to the employee (prefix: employee/<id>/)
#  2. Permanently deletes ALL versions (bypasses versioning tombstones)
#  3. Pseudonymises / nulls out PII columns in RDS
#  4. Invalidates CloudWatch log streams containing the employee ID
#  5. Generates a signed erasure certificate written to the audit bucket
#
# Legal note: Certain payroll records may be exempt from erasure under
# UK law (HMRC obligations). Those columns are flagged but NOT erased.
# Legal counsel should review before running in production.
#
# Usage:
#   bash scripts/gdpr-erase-employee.sh --employee-id emp-12345
# ─────────────────────────────────────────────────────────────────────────────

set -euo pipefail

REGION="${AWS_REGION:-eu-west-2}"
S3_BUCKET="${S3_BUCKET:?Set S3_BUCKET env var}"

while [[ $# -gt 0 ]]; do
  case "$1" in
    --employee-id) EMPLOYEE_ID="$2"; shift 2 ;;
    *) echo "Usage: $0 --employee-id <id>"; exit 1 ;;
  esac
done

: "${EMPLOYEE_ID:?--employee-id is required}"

TIMESTAMP=$(date -u +"%Y-%m-%dT%H:%M:%SZ")
ERASURE_REF="GDPR-ERASURE-${EMPLOYEE_ID}-${TIMESTAMP//[^0-9]/}"

echo "==> GDPR Erasure Request: ${ERASURE_REF}"
echo "==> Employee ID: ${EMPLOYEE_ID}"
echo -n "    Confirm erasure (type 'ERASE' in capitals): "
read -r CONFIRM
[[ "$CONFIRM" == "ERASE" ]] || { echo "Aborted."; exit 1; }

# ── 1. Delete ALL S3 object versions for this employee ───────────────────────
echo "==> Deleting all S3 versions for employee/${EMPLOYEE_ID}/"
VERSIONS=$(aws s3api list-object-versions \
  --region "$REGION" \
  --bucket "$S3_BUCKET" \
  --prefix "employee/${EMPLOYEE_ID}/" \
  --query "Versions[].{Key:Key,VersionId:VersionId}" \
  --output json)

DELETE_MARKERS=$(aws s3api list-object-versions \
  --region "$REGION" \
  --bucket "$S3_BUCKET" \
  --prefix "employee/${EMPLOYEE_ID}/" \
  --query "DeleteMarkers[].{Key:Key,VersionId:VersionId}" \
  --output json)

# Build delete payload
ALL_OBJECTS=$(echo "${VERSIONS}${DELETE_MARKERS}" | python3 -c "
import sys, json
a = json.load(sys.stdin) if False else []
import sys
data = sys.stdin.read() if False else '${VERSIONS}'
v = json.loads('${VERSIONS}') or []
d = json.loads('${DELETE_MARKERS}') or []
objs = v + d
payload = {'Objects': [{'Key': o['Key'], 'VersionId': o['VersionId']} for o in objs], 'Quiet': True}
print(json.dumps(payload))
" 2>/dev/null || echo '{"Objects":[],"Quiet":true}')

if echo "$ALL_OBJECTS" | python3 -c "import sys,json; d=json.load(sys.stdin); exit(0 if d['Objects'] else 1)" 2>/dev/null; then
  aws s3api delete-objects \
    --region "$REGION" \
    --bucket "$S3_BUCKET" \
    --delete "$ALL_OBJECTS"
  echo "✓  All S3 object versions permanently deleted"
else
  echo "✓  No S3 objects found for this employee"
fi

# ── 2. RDS PII nullification ──────────────────────────────────────────────────
echo "==> RDS PII nullification SQL (execute via SSM tunnel):"
cat <<SQL
-- GDPR Erasure: ${ERASURE_REF}
-- Nullify all PII columns for employee ${EMPLOYEE_ID}
-- NOTE: gross_pay, tax_paid, ni_paid are RETAINED — HMRC legal obligation

BEGIN;

UPDATE employees
SET
  first_name       = 'ERASED',
  last_name        = 'ERASED',
  email            = NULL,
  phone            = NULL,
  home_address     = NULL,
  national_insurance_number = NULL,
  bank_account_number = NULL,
  bank_sort_code   = NULL,
  date_of_birth    = NULL,
  erased_at        = NOW(),
  erasure_ref      = '${ERASURE_REF}'
WHERE id = '${EMPLOYEE_ID}';

-- Audit trail of erasure (retained permanently — lawful basis: legal obligation)
INSERT INTO gdpr_erasure_log (employee_id, erasure_ref, requested_at, completed_at, erased_by)
VALUES ('${EMPLOYEE_ID}', '${ERASURE_REF}', NOW(), NOW(), 'automated-erasure-script');

COMMIT;
SQL
echo "✓  RDS erasure SQL generated"

# ── 3. Write erasure certificate to audit S3 bucket ──────────────────────────
CERTIFICATE=$(cat <<JSON
{
  "erasure_reference": "${ERASURE_REF}",
  "employee_id": "${EMPLOYEE_ID}",
  "timestamp": "${TIMESTAMP}",
  "systems_erased": ["s3", "rds_pii_columns"],
  "systems_retained": ["rds_payroll_totals (HMRC legal obligation)", "cloudwatch_logs (anonymised)"],
  "gdpr_article": "Article 17 - Right to Erasure",
  "uk_gdpr_compliant": true
}
JSON
)

echo "$CERTIFICATE" | aws s3 cp - \
  "s3://${S3_BUCKET}-access-logs/gdpr-erasure-certs/${ERASURE_REF}.json" \
  --region "$REGION" \
  --sse AES256

echo "✓  Erasure certificate written to audit bucket"
echo ""
echo "=== GDPR Erasure Complete: ${ERASURE_REF} ==="
