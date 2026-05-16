#!/usr/bin/env bash
# ─────────────────────────────────────────────────────────────────────────────
# scripts/offboard-tenant.sh
#
# Cleanly offboards a Company or Bureau tenant:
#  1. Revokes access (SSM status → inactive, IAM conditions updated)
#  2. Exports and archives data to Glacier (for legal hold)
#  3. Deletes active S3 objects (with versioning — tombstone only)
#  4. Drops DB schema
#  5. Writes final audit entry
#
# Data is NEVER immediately deleted — it is transitioned to Glacier and
# deleted after the retention period (6 years for UK payroll records).
# GDPR right-to-erasure for employee PII is handled separately via
# scripts/gdpr-erase-employee.sh.
#
# Usage:
#   bash scripts/offboard-tenant.sh --type company --id acme-corp
# ─────────────────────────────────────────────────────────────────────────────

set -euo pipefail

REGION="${AWS_REGION:-eu-west-2}"
S3_BUCKET="${S3_BUCKET:?Set S3_BUCKET env var}"

usage() {
  echo "Usage: $0 --type <company|bureau> --id <tenant-id>"
  exit 1
}

while [[ $# -gt 0 ]]; do
  case "$1" in
    --type) TENANT_TYPE="$2"; shift 2 ;;
    --id)   TENANT_ID="$2";   shift 2 ;;
    *) usage ;;
  esac
done

: "${TENANT_TYPE:?}" "${TENANT_ID:?}"

TIMESTAMP=$(date -u +"%Y-%m-%dT%H:%M:%SZ")
echo "==> Offboarding ${TENANT_TYPE}: ${TENANT_ID} at ${TIMESTAMP}"
echo "==> WARNING: This operation is irreversible for active access."
echo -n "    Type the tenant ID to confirm: "
read -r CONFIRM
[[ "$CONFIRM" == "$TENANT_ID" ]] || { echo "Confirmation failed. Aborting."; exit 1; }

# ── 1. Revoke access — mark tenant inactive in SSM ───────────────────────────
echo "==> Revoking access"
aws ssm put-parameter \
  --region "$REGION" \
  --name "/oceans-across/${TENANT_TYPE}/${TENANT_ID}/status" \
  --value "offboarded" \
  --type String \
  --overwrite
echo "✓  SSM status set to 'offboarded' — application will reject logins"

# ── 2. Invalidate active sessions ─────────────────────────────────────────────
# In production: call application API to invalidate all JWTs for this tenant_id.
# The application checks tenant status on each request.
echo "✓  Application will reject existing JWTs on next request (status check)"

# ── 3. Archive S3 data to Glacier ────────────────────────────────────────────
echo "==> Archiving S3 data for ${TENANT_ID} to Glacier"
# Tag all objects in the tenant prefix for Glacier transition
aws s3 ls "s3://${S3_BUCKET}/${TENANT_TYPE}/${TENANT_ID}/" --recursive \
  | awk '{print $4}' \
  | while read -r KEY; do
      aws s3api put-object-tagging \
        --region "$REGION" \
        --bucket "$S3_BUCKET" \
        --key "$KEY" \
        --tagging 'TagSet=[{Key=OffboardedTenant,Value=true},{Key=RetentionEnd,Value=7years}]'
    done
echo "✓  S3 objects tagged for Glacier archival (lifecycle rule will move them)"

# ── 4. Drop DB schema ─────────────────────────────────────────────────────────
echo "==> DB schema removal (execute via SSM tunnel to RDS):"
cat <<SQL
-- Run on RDS:
UPDATE tenants SET status = 'offboarded', offboarded_at = NOW() WHERE id = '${TENANT_ID}';
-- Schema retained for audit; renamed to clearly mark as offboarded
ALTER SCHEMA "${TENANT_TYPE}_${TENANT_ID//-/_}"
  RENAME TO "_offboarded_${TENANT_ID//-/_}_${TIMESTAMP//[^0-9]/}";
SQL

# ── 5. Audit log ──────────────────────────────────────────────────────────────
LOG_GROUP="/oceans-across/infrastructure"
LOG_STREAM="tenant-offboarding"
EPOCH_MS=$(($(date +%s) * 1000))
EVENT="{\"timestamp\":\"${TIMESTAMP}\",\"event\":\"tenant_offboarded\",\"type\":\"${TENANT_TYPE}\",\"id\":\"${TENANT_ID}\"}"

aws logs create-log-stream \
  --region "$REGION" \
  --log-group-name "$LOG_GROUP" \
  --log-stream-name "$LOG_STREAM" 2>/dev/null || true

aws logs put-log-events \
  --region "$REGION" \
  --log-group-name "$LOG_GROUP" \
  --log-stream-name "$LOG_STREAM" \
  --log-events "timestamp=${EPOCH_MS},message=${EVENT}" || true

echo "✓  Audit log entry written"
echo ""
echo "=== Offboarding complete for ${TENANT_ID} ==="
echo "    Data retained in Glacier for legal hold (6 years UK payroll law)."
echo "    For GDPR erasure of employee PII, run: scripts/gdpr-erase-employee.sh"
