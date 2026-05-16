# Oceans Across Payroll Platform — DevOps Assignment

> **Candidate submission** for the DevOps Engineer role at Oceans Across Pvt. Ltd.

---

## Table of Contents

1. [Repository Structure](#repository-structure)
2. [Architecture Overview](#architecture-overview)
3. [Setup Instructions](#setup-instructions)
4. [Task 1 — AWS Infrastructure](#task-1--aws-infrastructure)
5. [Task 2 — Multi-Tenancy Architecture](#task-2--multi-tenancy-architecture)
6. [Task 3 — Security & Access Control](#task-3--security--access-control)
7. [Task 4 — CI/CD Pipeline](#task-4--cicd-pipeline)
8. [Task 5 — Monitoring & Incident Readiness](#task-5--monitoring--incident-readiness)
9. [Task 6 — UK Compliance Considerations](#task-6--uk-compliance-considerations)
10. [Incident Response Runbook](#incident-response-runbook)
11. [Trade-offs & Decisions Log](#trade-offs--decisions-log)

---

## Repository Structure

```
oceans-across-devops/
├── .github/
│   └── workflows/
│       ├── deploy.yml          # Main CI/CD: build, test, deploy all three portals
│       └── terraform.yml       # Terraform plan on PR, apply on merge
├── terraform/
│   ├── main.tf                 # Root module — wires all sub-modules
│   ├── variables.tf            # All input variables with validation
│   ├── outputs.tf              # Key resource IDs for cross-module use
│   ├── environments/
│   │   └── dev/dev.tfvars      # Dev environment variable values
│   └── modules/
│       ├── vpc/                # VPC, subnets, IGW, NAT, route tables, NACLs
│       ├── ec2/                # Three tenant EC2 instances with IMDSv2
│       ├── rds/                # PostgreSQL with encryption, SSL enforcement
│       ├── s3/                 # Versioned, encrypted bucket with prefix isolation
│       ├── iam/                # Per-tenant roles, policies, instance profiles
│       ├── security-groups/    # Per-tenant SGs + RDS SG
│       └── monitoring/         # CloudWatch alarms, log groups, SNS, Config rules
├── docker/
│   ├── Dockerfile              # Multi-stage, non-root, health-checked image
│   ├── package.json
│   └── src/
│       ├── index.js            # Tenant-aware Node.js placeholder service
│       └── __tests__/
│           └── health.test.js  # Node built-in test runner tests
├── scripts/
│   ├── bootstrap-secrets.sh   # One-time Secrets Manager setup
│   ├── deploy-via-ssm.sh      # SSM-based deploy (no SSH, no ECR)
│   ├── onboard-tenant.sh      # Provision a new Company or Bureau
│   ├── offboard-tenant.sh     # Cleanly remove a tenant
│   └── gdpr-erase-employee.sh # GDPR Article 17 right-to-erasure
├── docs/
│   └── architecture.md        # Detailed architecture narrative
└── README.md                  # This file
```

---

## Architecture Overview

```
                           INTERNET
                              │
                      ┌───────▼────────┐
                      │  Application   │
                      │  Load Balancer │  (public subnets — HTTPS only)
                      │  (eu-west-2)   │
                      └──┬──────┬──┬───┘
                         │      │  │
              ┌──────────▼──┐ ┌─▼──▼────┐ ┌────────▼───┐
              │  Company    │ │  Bureau  │ │  Employee  │
              │  EC2        │ │  EC2     │ │  EC2       │
              │  t3.micro   │ │  t3.micro│ │  t3.micro  │
              │  IAM: co.   │ │  IAM:bu. │ │  IAM: emp. │
              │  SG: co.    │ │  SG: bu. │ │  SG: emp.  │
              └──────┬──────┘ └────┬─────┘ └──────┬─────┘
                     │             │               │
              Private Subnets (10.0.10.0/24, 10.0.11.0/24)
              ─────────────────────────────────────────────
                     │             │               │
                     └─────────────▼───────────────┘
                              ┌────▼────┐
                              │   RDS   │
                              │PostgreSQL│
                              │db.t3.micro│
                              │Encrypted│
                              │SSL-only │
                              └─────────┘

  S3 Bucket: oceans-across-payroll-docs
  ├── company/{tenant_id}/    ← Company IAM role only
  ├── bureau/{tenant_id}/     ← Bureau IAM role only
  └── employee/{emp_id}/      ← Employee IAM role (read-only)

  Availability Zones: eu-west-2a, eu-west-2b
  Region: eu-west-2 (London) — UK GDPR data residency
```

**Two security layers always active:**
1. **Application layer** — JWT tenant_id claim scopes every DB query
2. **Infrastructure layer** — IAM role + S3 bucket policy block cross-tenant access even if the application layer fails entirely

---

## Setup Instructions

### Prerequisites

- AWS CLI v2 configured with an account in `eu-west-2`
- Terraform >= 1.5.0
- Docker (for local testing)
- Node.js >= 20 (for local testing)

### Step 1 — Clone and configure

```bash
git clone https://github.com/YOUR_USERNAME/oceans-across-devops.git
cd oceans-across-devops

# Copy and populate the dev tfvars
cp terraform/environments/dev/dev.tfvars.example terraform/environments/dev/dev.tfvars
# Edit dev.tfvars — add your AWS account ID
```

### Step 2 — Bootstrap secrets (one-time)

```bash
export AWS_REGION=eu-west-2
export ENVIRONMENT=dev
bash scripts/bootstrap-secrets.sh
# Follow prompts to enter passwords
# Copy the output db_password_secret_arn into dev.tfvars
```

### Step 3 — Deploy infrastructure

```bash
cd terraform
terraform init
terraform plan -var-file="environments/dev/dev.tfvars"
terraform apply -var-file="environments/dev/dev.tfvars"
```

### Step 4 — Build and test the service locally

```bash
cd docker
npm ci
TENANT_TYPE=company npm test
docker build -t oceans-across-payroll-service:local .
docker run -p 8080:8080 -e TENANT_TYPE=company oceans-across-payroll-service:local
curl http://localhost:8080/health
```

### Step 5 — Configure GitHub Actions

In your GitHub repository settings → Secrets and variables → Actions, add:

| Secret | Description |
|--------|-------------|
| `AWS_ROLE_ARN` | ARN of the OIDC-enabled IAM role for GitHub Actions |
| `AWS_ACCOUNT_ID` | Your AWS account ID |
| `DB_SECRET_ARN` | ARN from bootstrap-secrets.sh output |
| `COMPANY_INSTANCE_ID` | EC2 instance ID from Terraform output |
| `BUREAU_INSTANCE_ID` | EC2 instance ID from Terraform output |
| `EMPLOYEE_INSTANCE_ID` | EC2 instance ID from Terraform output |

### Step 6 — Cleanup (mandatory after testing)

```bash
cd terraform
terraform destroy -var-file="environments/dev/dev.tfvars"
# Verify in AWS console: no EC2/RDS instances running
```

---

## Task 1 — AWS Infrastructure

### VPC Design

The VPC (`10.0.0.0/16`) spans two availability zones (`eu-west-2a`, `eu-west-2b`) with two subnet tiers:

- **Public subnets** (`10.0.1.0/24`, `10.0.2.0/24`): Hold only the NAT Gateway and Application Load Balancer. No EC2 instances run here.
- **Private subnets** (`10.0.10.0/24`, `10.0.11.0/24`): All EC2 instances and RDS. No direct internet route — all outbound goes through the NAT Gateway.

**NACLs** are the stateless firewall layer. Private subnet NACLs allow only:
- Inbound HTTPS (443) from within the VPC
- Application ports (8080–8082) from the VPC
- PostgreSQL (5432) from within the VPC
- Ephemeral return traffic (1024–65535)
- Everything else is explicitly denied at rule 32766

### EC2 Instances

Three `t3.micro` instances, one per tenant type, all in private subnets:

| Instance | Tenant | Port | Subnet |
|----------|--------|------|--------|
| company-portal | Company | 8080 | eu-west-2a private |
| bureau-portal | Bureau | 8081 | eu-west-2a private |
| employee-portal | Employee | 8082 | eu-west-2b private |

All instances have:
- **IMDSv2 enforced** — `http_tokens = required` prevents SSRF attacks using the instance metadata service
- **Encrypted EBS volumes** (gp3)
- **SSM Session Manager** enabled — no SSH (port 22 never opened)
- **No public IP** — `map_public_ip_on_launch = false`

### RDS PostgreSQL

- Engine: PostgreSQL 15.4, `db.t3.micro`
- `publicly_accessible = false` — enforced in Terraform
- `storage_encrypted = true` — AES-256 at rest
- SSL enforced via `rds.force_ssl = 1` parameter group
- Automated backups: 7-day retention
- Connection, disconnection, and slow query logging enabled

### S3

- Versioning enabled — full history of all payroll documents
- AES-256 SSE-S3 encryption
- All public access blocked at the account level
- Lifecycle: Standard → Glacier at 90 days; expire at 2190 days (~6 years, UK payroll record requirement)
- Access logging to a separate audit bucket

---

## Task 2 — Multi-Tenancy Architecture

### 2a. Tenant Isolation Strategy

**Decision: Shared database with schema-per-tenant (hybrid)**

Three tenancy models were considered:

| Model | Isolation | Cost | Chosen? |
|-------|-----------|------|---------|
| Shared DB, shared schema with `tenant_id` column | Weakest — relies entirely on app logic | Cheapest | ✗ |
| Schema-per-tenant | Strong — PostgreSQL schema boundary | Moderate | ✓ |
| Database-per-tenant | Strongest | High (3× RDS instances) | ✗ |

**Why schema-per-tenant:** A shared schema with only a `tenant_id` column relies on the application correctly filtering every single query — one missing `WHERE tenant_id = ?` leaks all data. PostgreSQL schemas provide a namespace boundary enforced by the database engine itself, not just application code. Database-per-tenant would provide the strongest isolation but triples RDS costs and is not free-tier compatible.

**Tenant context propagation:**

```
1. User authenticates → application validates credentials → issues JWT
   JWT payload: { tenant_id, tenant_type, user_id, exp }
   JWT is signed with a per-tenant signing key (from Secrets Manager)

2. Every API request:
   - Middleware extracts and verifies JWT signature
   - Sets PostgreSQL search_path: SET search_path = 'company_{tenant_id}'
   - All queries execute within that schema — no cross-tenant access possible

3. The application NEVER accepts tenant_id from the request body/query string.
   It is always derived from the verified JWT only.
```

**Cross-tenant leakage prevention:**

```sql
-- Connection setup on every request (middleware):
SET search_path = 'company_acme_corp', public;

-- Now this query is automatically scoped — employees table is
-- company_acme_corp.employees, not any other tenant's schema:
SELECT * FROM employees WHERE id = $1;
-- Equivalent to: SELECT * FROM company_acme_corp.employees WHERE id = $1;
```

A Bureau user cannot reach `company_acme_corp.employees` because their JWT sets `search_path = 'bureau_global_payroll'`.

### 2b. Access Boundaries at the Infrastructure Layer

IAM roles are scoped per tenant type (see `terraform/modules/iam/main.tf`):

**S3 prefix isolation — two layers:**

Layer 1 (IAM policy — identity-based):
```json
{ "Effect": "Deny", "Action": "s3:*",
  "Resource": ["arn:aws:s3:::bucket/bureau/*", "arn:aws:s3:::bucket/employee/*"] }
```

Layer 2 (S3 bucket policy — resource-based):
```json
{ "Effect": "Deny", "Principal": {"AWS": "company-role-arn"}, "Action": "s3:*",
  "Resource": ["arn:aws:s3:::bucket/bureau/*", "arn:aws:s3:::bucket/employee/*"] }
```

Both layers must independently allow for access to be granted. If the application sends the wrong tenant's IAM role, the S3 bucket policy still blocks the request — the infrastructure layer does not depend on the application layer.

**Explicit deny over implicit deny:** All policies use explicit `Deny` statements (not just the absence of `Allow`) for cross-tenant resources. An explicit `Deny` overrides any `Allow` and cannot be bypassed by any means short of root account access.

### 2c. Tenant Onboarding & Offboarding

**Onboarding** (`scripts/onboard-tenant.sh`):

1. S3 prefix placeholder object created (`company/{id}/.tenant_init`)
2. SSM parameters written: display name, status = `active`
3. PostgreSQL schema created: `company_{tenant_id}`, granted to app user
4. Tenant record inserted into the `tenants` table
5. Audit log entry written to CloudWatch

**Offboarding** (`scripts/offboard-tenant.sh`):

1. SSM status set to `offboarded` — application rejects all logins immediately
2. Existing JWTs rejected on next request (application checks tenant status)
3. S3 objects tagged for Glacier archival (retained 6 years, legal obligation)
4. DB schema renamed to `_offboarded_` prefix — data retained for audit
5. Audit trail entry written and permanently retained

**GDPR erasure** (`scripts/gdpr-erase-employee.sh`):

Separate from offboarding — handles Article 17 right-to-erasure for individual employees. Permanently deletes all S3 versions, nullifies PII columns in RDS (retaining HMRC-required totals), and issues a signed erasure certificate.

---

## Task 3 — Security & Access Control

### 3a. IAM & Least-Privilege

Every role follows least-privilege:

- **Company role**: `s3:GetObject/PutObject/DeleteObject` on `company/*` only; explicit `Deny` on `bureau/*` and `employee/*`
- **Bureau role**: same pattern for `bureau/*`
- **Employee role**: `s3:GetObject` (read-only) on `employee/*` only
- **No wildcard resources** (`*`) in any resource-specific permission
- **SSM Session Manager** actions on `*` resource is unavoidable (AWS service requirement) but grants no data access

No IAM users are created — roles only. No long-lived access keys. GitHub Actions uses OIDC federation to assume a role per-run.

### 3b. Secrets Management

```
┌──────────────────────────────────────────────────────────────────┐
│  What lives where                                                │
│                                                                  │
│  AWS Secrets Manager:                                            │
│    oceans-across/shared/db-master-dev     ← RDS master password  │
│    oceans-across/company/db-password      ← App DB user password │
│    oceans-across/company/jwt-signing-key  ← JWT secret           │
│    oceans-across/bureau/db-password       ← Same pattern         │
│    oceans-across/employee/db-password     ← Same pattern         │
│                                                                  │
│  SSM Parameter Store (non-sensitive config):                     │
│    /oceans-across/company/{id}/display_name                      │
│    /oceans-across/company/{id}/status                            │
│    /oceans-across/shared/db-host          ← RDS endpoint         │
│                                                                  │
│  Never in:                                                       │
│    ✗ Environment variables in GitHub Actions YAML                │
│    ✗ Terraform tfvars files (secret values)                      │
│    ✗ Docker image layers                                         │
│    ✗ Application logs                                            │
│    ✗ EC2 user_data (visible in AWS console)                      │
└──────────────────────────────────────────────────────────────────┘
```

Secrets are injected at container startup via the SSM deploy script — the EC2 instance's IAM role fetches secrets directly from Secrets Manager, passing them as container environment variables over the local Unix socket (never leaving the instance unencrypted).

### 3c. Encryption

| Layer | Mechanism |
|-------|-----------|
| RDS at rest | `storage_encrypted = true` (AES-256, AWS-managed key) |
| EBS volumes | `encrypted = true` on all EC2 root volumes |
| S3 at rest | SSE-S3 (AES-256) with `bucket_key_enabled = true` |
| S3 in transit | Bucket policy denies any request where `aws:SecureTransport = false` |
| RDS in transit | Parameter group: `rds.force_ssl = 1` — connections without SSL are refused |
| EC2 → RDS | PostgreSQL SSL (`sslmode=require` in connection string) |
| Internet → ALB | TLS 1.2+ (ALB listener, certificate from ACM) |
| ALB → EC2 | HTTPS on internal VPC (self-signed or ACM private CA) |
| Secrets Manager | All secrets encrypted with AWS-managed KMS key |
| SNS topic | Encrypted with `alias/aws/sns` |

### 3d. Network Security

**Security Groups** (stateful):

- Company, Bureau, Employee SGs: inbound only from VPC CIDR on their specific port; outbound to RDS SG on 5432 and to internet (443 for AWS APIs)
- RDS SG: inbound from tenant SGs only (three separate `aws_security_group_rule` resources); effectively deny-all egress
- No `0.0.0.0/0` inbound rule exists on any private-tier SG

**NACLs** (stateless, defence-in-depth):

- Private subnet NACL explicitly denies everything not in the allowlist
- Public subnet NACL allows only HTTPS (443) and ephemeral return traffic

**Cross-tenant traffic prevention:**

Each tenant's EC2 instance has only its own SG. The Company SG allows inbound only on port 8080; the Bureau SG on 8081; Employee on 8082. Even within the VPC, a request from the Company EC2 to the Bureau EC2's port 8081 would be allowed by NACLs (same VPC CIDR) but the routing only goes through the application, which enforces tenant isolation at the JWT layer. For stronger isolation in a future iteration, each tenant would get its own subnet CIDR, and NACLs would deny inter-tenant subnet traffic explicitly.

---

## Task 4 — CI/CD Pipeline

### Pipeline Design

```
Push to main
     │
     ▼
┌─────────────┐
│  test job   │  Lint, npm test, terraform fmt/validate
└──────┬──────┘
       │ (pass)
       ▼
┌─────────────┐
│  build job  │  Docker multi-stage build, save as tarball artifact
└──────┬──────┘
       │
  ┌────┴───────────────────────┐
  ▼            ▼               ▼
deploy-company  deploy-bureau  deploy-employee
  │              │              │
  └────────── independent ──────┘
               parallel
```

**Why three separate deploy jobs?** Teams (frontend connecting to Company portal, backend maintaining Bureau portal, AI team on Employee portal) can:
- Deploy their service without touching others
- Independently gate deployments with GitHub Environment protection rules
- Track deployment history per service in GitHub

**No container registry needed:** The Docker image is saved as a tarball artifact, uploaded to S3 by the pipeline (using the IAM role), then pulled by the EC2 instance using its own IAM role. This avoids ECR costs and stays within the free tier.

**No SSH — SSM Run Command:** The deploy script sends commands via `aws ssm send-command`. Port 22 is never opened. The EC2 instance must have the SSM agent running (installed in user_data) and an IAM role with the Session Manager permissions.

**Environment-specific config:**

```yaml
# Secrets never appear in YAML — they are GitHub repository secrets
# accessed only as ${{ secrets.SECRET_NAME }}
# The workflow itself contains no credentials, ARNs, or IPs
```

For dev vs prod, separate GitHub Environments are used:
- `production-company` / `production-bureau` / `production-employee` require manual approval
- Dev environments (future) skip approval

---

## Task 5 — Monitoring & Incident Readiness

### CloudWatch Alarms

| Alarm | Metric | Threshold | Period | Action |
|-------|--------|-----------|--------|--------|
| `*-cpu-high` | EC2 CPUUtilization | > 80% | 2 × 5 min | SNS alert |
| `*-status-check-failed` | EC2 StatusCheckFailed | > 0 | 1 × 1 min | SNS alert |
| `rds-connections-high` | DatabaseConnections | > 80 | 2 × 5 min | SNS alert |
| `rds-storage-low` | FreeStorageSpace | < 5 GB | 1 × 5 min | SNS alert |

### Log Groups

| Log Group | Source | Retention |
|-----------|--------|-----------|
| `/oceans-across/company/application` | Company EC2 app logs | 365 days |
| `/oceans-across/bureau/application` | Bureau EC2 app logs | 365 days |
| `/oceans-across/employee/application` | Employee EC2 app logs | 365 days |
| `/oceans-across/infrastructure` | Audit/onboarding events | 365 days |
| `/aws/rds/instance/.../postgresql` | RDS connection/query logs | 365 days |

365-day retention is chosen as a balance between the UK payroll audit requirement (6 years for financial records) and CloudWatch log storage costs. Raw payroll data lives in S3 (Glacier); logs are a secondary operational record.

### SNS Alert

`oceans-across-critical-alerts-{env}` — encrypted SNS topic with email subscription to `devops@oceansacross.com`. Receives alerts from all CloudWatch alarms and the EventBridge rule that fires when AWS Config detects the RDS instance has been made publicly accessible.

---

## Incident Response Runbook

### Scenario: RDS Instance Accidentally Made Publicly Accessible

---

**Severity:** P0 — Critical. An RDS instance containing payroll PII exposed to the internet constitutes a potential data breach under UK GDPR Article 33 (72-hour notification obligation).

---

#### Phase 1 — Detect (0–5 minutes)

**Automated detection (already configured):**
- AWS Config rule `rds-not-publicly-accessible` triggers `NON_COMPLIANT` evaluation
- EventBridge rule fires → SNS topic → email to `devops@oceansacross.com`

**Manual detection signals to watch for:**
- Unexpected CloudWatch alarm: `rds-connections-high` with no corresponding app-layer traffic spike
- VPC Flow Logs show inbound TCP 5432 from non-VPC CIDR (`0.0.0.0/0`)
- CloudTrail event: `ModifyDBInstance` with `PubliclyAccessible: true`

---

#### Phase 2 — Investigate (5–15 minutes)

```bash
# 1. Confirm the RDS instance is publicly accessible
aws rds describe-db-instances \
  --db-instance-identifier oceans-across-postgres-prod \
  --query "DBInstances[0].PubliclyAccessible"
# Expected: true (the problem), should be: false

# 2. Check who made the change and when
aws cloudtrail lookup-events \
  --lookup-attributes AttributeKey=ResourceName,AttributeValue=oceans-across-postgres-prod \
  --start-time "$(date -u -d '2 hours ago' +%Y-%m-%dT%H:%M:%SZ)" \
  --query "Events[?EventName=='ModifyDBInstance']"
# Identify: UserIdentity.arn (who), EventTime (when), requestParameters (what)

# 3. Check VPC Flow Logs for actual external connection attempts
# In CloudWatch Logs Insights:
# Log group: VPC Flow Logs (configure if not already)
# Query:
# fields @timestamp, srcAddr, dstAddr, dstPort, action
# | filter dstPort = 5432 and action = "ACCEPT"
# | filter not startswith(srcAddr, "10.0.")
# | sort @timestamp desc
# | limit 50

# 4. Check RDS security group — confirm whether SG also allows 5432 from 0.0.0.0/0
aws ec2 describe-security-groups \
  --group-ids sg-XXXXXXXX \
  --query "SecurityGroups[0].IpPermissions[?FromPort==\`5432\`]"
```

---

#### Phase 3 — Contain (15–20 minutes)

**Immediate fix — remediate via AWS CLI (fastest path):**

```bash
# Remove public accessibility immediately
aws rds modify-db-instance \
  --db-instance-identifier oceans-across-postgres-prod \
  --no-publicly-accessible \
  --apply-immediately

# Verify
aws rds describe-db-instances \
  --db-instance-identifier oceans-across-postgres-prod \
  --query "DBInstances[0].PubliclyAccessible"
# Must return: false

# If security group was also opened — revoke the rule
aws ec2 revoke-security-group-ingress \
  --group-id sg-XXXXXXXX \
  --protocol tcp \
  --port 5432 \
  --cidr 0.0.0.0/0
```

**Terraform remediation (correct state drift):**

```bash
cd terraform
terraform plan -var-file="environments/prod/prod.tfvars"
# Review the plan — should show no change to publicly_accessible (already false in code)
terraform apply -var-file="environments/prod/prod.tfvars"
# This restores Terraform as the source of truth and prevents future drift
```

---

#### Phase 4 — Assess Data Exposure (20–60 minutes)

```bash
# 1. How long was it exposed? (CloudTrail)
aws cloudtrail lookup-events \
  --lookup-attributes AttributeKey=ResourceName,AttributeValue=oceans-across-postgres-prod \
  --query "Events[?EventName=='ModifyDBInstance'] | sort_by(@, &EventTime)"

# 2. Were any external connections accepted?
# Re-run VPC Flow Log query (Phase 2, step 3) with the exposure window

# 3. Check RDS connection logs for external IPs
# CloudWatch Logs group: /aws/rds/instance/oceans-across-postgres-prod/postgresql
# Search for: connection from (look for non-10.0.x.x source IPs)

# 4. Review enhanced monitoring for any unusual query patterns
```

---

#### Phase 5 — Recover & Harden (1–4 hours)

1. **Rotate all database credentials immediately:**
   ```bash
   # Generate new master password
   aws secretsmanager rotate-secret \
     --secret-id oceans-across/shared/db-master-prod
   # Restart application services to pick up new credentials
   ```

2. **Force-terminate any active suspicious sessions on RDS:**
   ```sql
   SELECT pg_terminate_backend(pid)
   FROM pg_stat_activity
   WHERE client_addr NOT LIKE '10.0.%'
   AND state != 'idle';
   ```

3. **Enable AWS Config auto-remediation** (if not already):
   - Config rule `rds-not-publicly-accessible` → SSM Automation document `AWS-DisablePublicAccessForRDSInstance`

4. **Add SCP (Service Control Policy)** to prevent future incidents:
   ```json
   { "Effect": "Deny", "Action": "rds:ModifyDBInstance",
     "Resource": "*",
     "Condition": { "StringEquals": { "rds:PubliclyAccessible": "true" } } }
   ```

---

#### Phase 6 — Notify & Document

- **If external connections were confirmed:** Notify Data Protection Officer immediately. UK GDPR Article 33 requires ICO notification within 72 hours of becoming aware of a breach.
- **If no external connections confirmed:** Document as near-miss. Still notify DPO for internal records.
- **Post-incident review:** Document timeline, root cause (who made the change and why), and prevention measures in a blameless post-mortem.

---

## Task 6 — UK Compliance Considerations

### 1. AWS-Native Controls for UK GDPR Compliance

**Data minimisation and classification:**
- All S3 objects tagged with `DataClass = Sensitive-PII` and `Compliance = UK-GDPR`
- IAM resource tags used to enforce access boundaries
- CloudWatch log groups exclude PII from log messages (application responsibility, documented in coding standards)

**Encryption:**
- All PII at rest encrypted with AES-256 (RDS, S3, EBS)
- All PII in transit protected by TLS 1.2+ (enforced at the bucket policy and RDS parameter group level)
- Secrets Manager encrypts all stored credentials with KMS

**Access control and audit:**
- CloudTrail enabled in all regions to log every API call (who accessed what data, when)
- RDS connection and query logging to CloudWatch — establishes an audit trail of data access
- S3 access logging to a separate dedicated audit bucket
- All CloudWatch log groups set to 365-day retention (balances GDPR audit requirement and cost)

**Data breach readiness:**
- AWS Config rules detect and alert on misconfigurations (RDS public access, S3 public access, etc.)
- SNS topic and EventBridge integration ensure the team is alerted within minutes of a misconfiguration

**Consent and purpose limitation:**
- Application-level concern, but infrastructure supports it: each tenant type has a separate schema, preventing accidental cross-purpose data usage

### 2. Data Residency Within UK/EU

- **Primary region: `eu-west-2` (London)** — all resources provisioned exclusively in this region
- Terraform `variables.tf` includes a validation rule that rejects any region outside `["eu-west-2", "eu-west-1", "eu-central-1"]`
- **S3 bucket policy** (future addition): Add `aws:RequestedRegion` condition to deny requests targeting non-EU endpoints
- **No cross-region replication** configured — data does not leave EU/UK
- **Service Control Policy** (recommended for production): Deny `ec2:RunInstances`, `rds:CreateDBInstance`, `s3:CreateBucket` in any non-EU region at the AWS Organizations level

```json
{
  "Effect": "Deny",
  "Action": ["ec2:RunInstances", "rds:CreateDBInstance", "s3:CreateBucket"],
  "Resource": "*",
  "Condition": {
    "StringNotEquals": {
      "aws:RequestedRegion": ["eu-west-1", "eu-west-2", "eu-central-1"]
    }
  }
}
```

### 3. GDPR Right to Erasure (Article 17)

The erasure process is implemented in `scripts/gdpr-erase-employee.sh` and covers:

**S3 (documents):**
Permanently deletes ALL object versions for the employee prefix — not just current versions. Versioning is designed for audit trails, not to circumvent erasure requests. `aws s3api delete-objects` is called with every `VersionId` listed via `list-object-versions`.

**RDS (structured data):**
PII columns are nullified and replaced with `'ERASED'`:
- `first_name`, `last_name`, `email`, `phone`, `home_address`
- `national_insurance_number`, `bank_account_number`, `bank_sort_code`
- `date_of_birth`

**Retained data (lawful basis: legal obligation):**
- `gross_pay`, `tax_paid`, `ni_paid` — HMRC requires employers to retain payroll records for 3 years from the tax year end (we retain 6 years conservatively)
- The erasure log entry itself — retained permanently as proof of compliance

**CloudWatch logs:**
Application logs may contain employee IDs (not PII). Log groups have a 365-day expiry, providing eventual automatic deletion. If specific log streams must be deleted immediately, `aws logs delete-log-stream` can be scripted.

**Erasure certificate:**
A JSON certificate is written to the audit S3 bucket documenting: which systems were erased, which were retained (and why), the timestamp, and a unique erasure reference. This is the evidence provided if the ICO requests proof of erasure.

---

## Trade-offs & Decisions Log

| Decision | Chosen | Rejected | Reason |
|----------|--------|----------|--------|
| Tenancy model | Schema-per-tenant | Database-per-tenant | Cost (free tier); schema boundary is sufficient for this scale |
| CI/CD deploy method | SSM Run Command + S3 tarball | ECR + ECS | No paid container registry needed; stays free-tier |
| SSH access | Disabled — SSM Session Manager only | EC2 key pair + port 22 | Zero attack surface; no key management overhead |
| AWS credentials in CI | OIDC federation | Long-lived IAM access keys | No rotating secrets; least-privilege per-run |
| Secrets injection | Secrets Manager fetched at container start | Env vars in pipeline YAML | Secrets never leave AWS; not exposed in logs |
| NACLs | Explicit deny-all with allowlist | Default allow | Defence-in-depth; NACLs are stateless second layer |
| Multi-AZ | Dev: no; Prod: yes (conditional) | Always-on multi-AZ | Free-tier constraint in dev |
| Log retention | 365 days | 90 days | UK GDPR audit trail; balance vs cost |

---

*Submission prepared for Oceans Across Pvt. Ltd. DevOps Engineer assignment.*
*All infrastructure targets AWS Free Tier eligible services only.*
*No live resources are left running after submission.*
