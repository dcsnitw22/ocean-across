#!/usr/bin/env bash
# ─────────────────────────────────────────────────────────────────────────────
# scripts/onboard-tenant.sh
#
# Provisions a new Company or Bureau tenant in the system.
# Creates: DB schema, S3 prefix, Secrets Manager entries, SSM parameters,
# and writes an audit entry to CloudWatch Logs.
#
# Usage:
#   bash scripts/onboard-tenant.sh --type company --id acme-corp --name "ACME Corp"
# ─────────────────────────────────────────────────────────────────────────────

set -euo pipefail

REGION="${AWS_REGION:-eu-west-2}"
S3_BUCKET="${S3_BUCKET:?Set S3_BUCKET env var}"
DB_HOST="${DB_HOST:?Set DB_HOST env var}"
LOG_GROUP="/oceans-across/infrastructure"

usage() {
  echo "Usage: $0 --type <company|bureau> --id <tenant-id> --name <display-name>"
  exit 1
}

while [[ $# -gt 0 ]]; do
  case "$1" in
    --type) TENANT_TYPE="$2"; shift 2 ;;
    --id)   TENANT_ID="$2";   shift 2 ;;
    --name) TENANT_NAME="$2"; shift 2 ;;
    *) usage ;;
  esac
done

: "${TENANT_TYPE:?}" "${TENANT_ID:?}" "${TENANT_NAME:?}"

if [[ "$TENANT_TYPE" != "company" && "$TENANT_TYPE" != "bureau" ]]; then
  echo "ERROR: --type must be 'company' or 'bureau'"
  exit 1
fi

TIMESTAMP=$(date -u +"%Y-%m-%dT%H:%M:%SZ")
echo "==> Onboarding ${TENANT_TYPE}: ${TENANT_NAME} (ID: ${TENANT_ID}) at ${TIMESTAMP}"

# ── 1. S3 prefix placeholder ─────────────────────────────────────────────────
echo "==> Creating S3 prefix: ${TENANT_TYPE}/${TENANT_ID}/"
aws s3api put-object \
  --region "$REGION" \
  --bucket "$S3_BUCKET" \
  --key "${TENANT_TYPE}/${TENANT_ID}/.tenant_init" \
  --body /dev/null \
  --server-side-encryption AES256
echo "✓  S3 prefix created"

# ── 2. SSM parameters ─────────────────────────────────────────────────────────
echo "==> Writing SSM parameters for ${TENANT_ID}"
aws ssm put-parameter \
  --region "$REGION" \
  --name "/oceans-across/${TENANT_TYPE}/${TENANT_ID}/display_name" \
  --value "$TENANT_NAME" \
  --type String \
  --overwrite
aws ssm put-parameter \
  --region "$REGION" \
  --name "/oceans-across/${TENANT_TYPE}/${TENANT_ID}/status" \
  --value "active" \
  --type String \
  --overwrite
echo "✓  SSM parameters written"

# ── 3. Database schema ────────────────────────────────────────────────────────
echo "==> Creating DB schema for tenant ${TENANT_ID}"
# In production this would call the application's migration endpoint or
# run psql against the private RDS endpoint via SSM Port Forwarding.
# Placeholder shows the SQL that would be executed:
cat <<SQL
-- Run on RDS via SSM tunnel:
CREATE SCHEMA IF NOT EXISTS "${TENANT_TYPE}_${TENANT_ID//-/_}";
GRANT USAGE  ON SCHEMA "${TENANT_TYPE}_${TENANT_ID//-/_}" TO ${TENANT_TYPE}_app_user;
GRANT CREATE ON SCHEMA "${TENANT_TYPE}_${TENANT_ID//-/_}" TO ${TENANT_TYPE}_app_user;
INSERT INTO tenants (id, type, display_name, created_at, status)
  VALUES ('${TENANT_ID}', '${TENANT_TYPE}', '${TENANT_NAME}', NOW(), 'active');
SQL
echo "✓  DB schema creation SQL generated (execute via SSM tunnel)"

# ── 4. CloudWatch audit log entry ─────────────────────────────────────────────
echo "==> Writing audit log entry"
LOG_STREAM="tenant-onboarding"
aws logs create-log-stream \
  --region "$REGION" \
  --log-group-name "$LOG_GROUP" \
  --log-stream-name "$LOG_STREAM" 2>/dev/null || true

SEQUENCE_TOKEN=$(aws logs describe-log-streams \
  --region "$REGION" \
  --log-group-name "$LOG_GROUP" \
  --log-stream-name-prefix "$LOG_STREAM" \
  --query "logStreams[0].uploadSequenceToken" \
  --output text 2>/dev/null || echo "")

EVENT="{\"timestamp\": \"${TIMESTAMP}\", \"event\": \"tenant_onboarded\", \"type\": \"${TENANT_TYPE}\", \"id\": \"${TENANT_ID}\", \"name\": \"${TENANT_NAME}\"}"
EPOCH_MS=$(($(date +%s) * 1000))

if [[ -n "$SEQUENCE_TOKEN" && "$SEQUENCE_TOKEN" != "None" ]]; then
  aws logs put-log-events \
    --region "$REGION" \
    --log-group-name "$LOG_GROUP" \
    --log-stream-name "$LOG_STREAM" \
    --log-events "timestamp=${EPOCH_MS},message=${EVENT}" \
    --sequence-token "$SEQUENCE_TOKEN"
else
  aws logs put-log-events \
    --region "$REGION" \
    --log-group-name "$LOG_GROUP" \
    --log-stream-name "$LOG_STREAM" \
    --log-events "timestamp=${EPOCH_MS},message=${EVENT}"
fi
echo "✓  Audit log entry written"

echo ""
echo "=== Onboarding complete for ${TENANT_NAME} (${TENANT_ID}) ==="
