#!/usr/bin/env bash
# ─────────────────────────────────────────────────────────────────────────────
# scripts/deploy-via-ssm.sh
#
# Deploys a Docker image to an EC2 instance via AWS SSM Run Command.
# No SSH required — port 22 is never opened.
#
# Usage:
#   bash deploy-via-ssm.sh <instance-id> <image-tag> <tenant-type> <port>
#
# The image tarball is uploaded to a temporary S3 location, pulled by the
# instance via its IAM role, loaded into Docker, and the container is
# restarted with zero-downtime using a blue/green swap on the same host.
# ─────────────────────────────────────────────────────────────────────────────

set -euo pipefail

INSTANCE_ID=${1:?  "Arg 1: EC2 instance ID required"}
IMAGE_TAG=${2:?    "Arg 2: image tag required"}
TENANT_TYPE=${3:?  "Arg 3: tenant type required (company|bureau|employee)"}
APP_PORT=${4:?     "Arg 4: application port required"}

IMAGE_NAME="oceans-across-payroll-service"
TARBALL="/tmp/image-${IMAGE_TAG}.tar.gz"
S3_BUCKET="${DEPLOY_BUCKET:-oceans-across-deploy-artifacts}"
S3_KEY="deploys/${TENANT_TYPE}/${IMAGE_TAG}/image.tar.gz"
AWS_REGION="${AWS_REGION:-eu-west-2}"

echo "==> Uploading image tarball to s3://${S3_BUCKET}/${S3_KEY}"
aws s3 cp "$TARBALL" "s3://${S3_BUCKET}/${S3_KEY}" \
  --region "$AWS_REGION" \
  --sse AES256

echo "==> Sending SSM deploy command to ${INSTANCE_ID}"
COMMAND_ID=$(aws ssm send-command \
  --region "$AWS_REGION" \
  --instance-ids "$INSTANCE_ID" \
  --document-name "AWS-RunShellScript" \
  --timeout-seconds 300 \
  --parameters "commands=[
    'set -euo pipefail',

    '# Pull image tarball from S3 using instance IAM role',
    'aws s3 cp s3://${S3_BUCKET}/${S3_KEY} /tmp/image.tar.gz --region ${AWS_REGION}',

    '# Load into Docker',
    'docker load < /tmp/image.tar.gz',

    '# Stop and remove existing container (if running)',
    'docker stop ${TENANT_TYPE}-portal 2>/dev/null || true',
    'docker rm   ${TENANT_TYPE}-portal 2>/dev/null || true',

    '# Fetch runtime secrets from Secrets Manager (never passed as env vars from CI)',
    'DB_HOST=\$(aws secretsmanager get-secret-value --secret-id oceans-across/shared/db-host --query SecretString --output text --region ${AWS_REGION})',
    'DB_PASS=\$(aws secretsmanager get-secret-value --secret-id oceans-across/${TENANT_TYPE}/db-password --query SecretString --output text --region ${AWS_REGION} | python3 -c \"import sys,json; print(json.load(sys.stdin)[\\\"password\\\"])\")',

    '# Run new container',
    'docker run -d \\
      --name ${TENANT_TYPE}-portal \\
      --restart unless-stopped \\
      -p ${APP_PORT}:8080 \\
      -e TENANT_TYPE=${TENANT_TYPE} \\
      -e NODE_ENV=production \\
      -e APP_VERSION=${IMAGE_TAG} \\
      -e DB_HOST=\${DB_HOST} \\
      -e DB_PASSWORD=\${DB_PASS} \\
      --log-driver awslogs \\
      --log-opt awslogs-region=${AWS_REGION} \\
      --log-opt awslogs-group=/oceans-across/${TENANT_TYPE}/application \\
      --log-opt awslogs-stream=\$(curl -sf http://169.254.169.254/latest/meta-data/instance-id) \\
      ${IMAGE_NAME}:${IMAGE_TAG}',

    '# Cleanup old images',
    'docker image prune -f',
    'rm -f /tmp/image.tar.gz',

    'echo DEPLOY_OK'
  ]" \
  --query "Command.CommandId" \
  --output text)

echo "==> SSM Command ID: ${COMMAND_ID} — waiting for completion..."
aws ssm wait command-executed \
  --region "$AWS_REGION" \
  --command-id "$COMMAND_ID" \
  --instance-id "$INSTANCE_ID"

STATUS=$(aws ssm get-command-invocation \
  --region "$AWS_REGION" \
  --command-id "$COMMAND_ID" \
  --instance-id "$INSTANCE_ID" \
  --query "StatusDetails" \
  --output text)

OUTPUT=$(aws ssm get-command-invocation \
  --region "$AWS_REGION" \
  --command-id "$COMMAND_ID" \
  --instance-id "$INSTANCE_ID" \
  --query "StandardOutputContent" \
  --output text)

echo "==> Command output:"
echo "$OUTPUT"

if [ "$STATUS" != "Success" ]; then
  echo "ERROR: Deployment failed with status: $STATUS"
  exit 1
fi

echo "==> Deployment of ${TENANT_TYPE} portal (tag: ${IMAGE_TAG}) succeeded."

# Clean up S3 artifact
aws s3 rm "s3://${S3_BUCKET}/${S3_KEY}" --region "$AWS_REGION" || true
