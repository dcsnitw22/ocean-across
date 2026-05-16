#!/usr/bin/env bash
# ─────────────────────────────────────────────────────────────────────────────
# scripts/bootstrap-secrets.sh
#
# One-time setup: creates all required secrets in AWS Secrets Manager.
# Run this BEFORE terraform apply. Outputs the secret ARNs needed for
# dev.tfvars.
#
# Usage:
#   AWS_REGION=eu-west-2 bash scripts/bootstrap-secrets.sh
#
# Never commit this script's output or any secret values to git.
# ─────────────────────────────────────────────────────────────────────────────

set -euo pipefail

REGION="${AWS_REGION:-eu-west-2}"
ENV="${ENVIRONMENT:-dev}"
PREFIX="oceans-across"

echo "==> Bootstrapping secrets in ${REGION} for environment: ${ENV}"

# ── RDS master password ───────────────────────────────────────────────────────
echo ""
echo "Enter the RDS master password (min 16 chars, stored in Secrets Manager):"
read -r -s DB_PASSWORD
echo ""

DB_SECRET_ARN=$(aws secretsmanager create-secret \
  --region "$REGION" \
  --name "${PREFIX}/shared/db-master-${ENV}" \
  --description "RDS PostgreSQL master password — payroll platform ${ENV}" \
  --secret-string "{\"password\":\"${DB_PASSWORD}\"}" \
  --query ARN --output text)
echo "✓  DB secret created: ${DB_SECRET_ARN}"

# ── Per-tenant DB passwords (application DB users, not master) ────────────────
for TENANT in company bureau employee; do
  echo ""
  echo "Enter DB password for ${TENANT} application user:"
  read -r -s TENANT_DB_PASS
  echo ""

  aws secretsmanager create-secret \
    --region "$REGION" \
    --name "${PREFIX}/${TENANT}/db-password" \
    --description "${TENANT^} portal DB user password — ${ENV}" \
    --secret-string "{\"password\":\"${TENANT_DB_PASS}\"}" \
    --query ARN --output text | xargs -I{} echo "✓  ${TENANT} DB secret: {}"
done

# ── Per-tenant JWT signing keys ───────────────────────────────────────────────
for TENANT in company bureau employee; do
  JWT_SECRET=$(openssl rand -base64 48)
  aws secretsmanager create-secret \
    --region "$REGION" \
    --name "${PREFIX}/${TENANT}/jwt-signing-key" \
    --description "${TENANT^} portal JWT signing key — ${ENV}" \
    --secret-string "{\"key\":\"${JWT_SECRET}\"}" \
    --query ARN --output text | xargs -I{} echo "✓  ${TENANT} JWT secret: {}"
done

# ── Shared DB host (populated after RDS is created) ──────────────────────────
aws secretsmanager create-secret \
  --region "$REGION" \
  --name "${PREFIX}/shared/db-host" \
  --description "RDS endpoint — updated by Terraform after apply" \
  --secret-string "PLACEHOLDER_UPDATED_BY_TERRAFORM" \
  --query ARN --output text | xargs -I{} echo "✓  DB host placeholder: {}"

echo ""
echo "=== Bootstrap complete ==="
echo ""
echo "Add this to your dev.tfvars:"
echo "  db_password_secret_arn = \"${DB_SECRET_ARN}\""
echo ""
echo "IMPORTANT: Never commit secret values or ARNs to git."
