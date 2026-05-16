# ai_log.md

# AI Usage Log — Oceans Across DevOps Assignment

## Overview

AI tools were used throughout this assignment as engineering assistants to help with:
- architecture brainstorming
- Terraform structure planning
- security review
- CI/CD workflow design
- documentation drafting
- incident response planning
- GDPR/compliance review

The primary AI tools used were:
- ChatGPT
- Claude

All AI-generated content was manually reviewed, modified, validated, and adapted to align with:
- the assignment requirements
- AWS service constraints listed in the assignment
- security best practices
- realistic operational considerations
- repository structure consistency

AI outputs were not accepted blindly. Multiple suggestions were refined, simplified, corrected, or rejected during implementation and documentation.

---

# Interaction 1 — Initial Assignment Breakdown

## Prompt

```text
I have a DevOps assignment for a payroll platform handling sensitive employee and payroll data.

Help me break down the requirements into:
- infrastructure
- multi-tenancy
- security
- CI/CD
- monitoring
- GDPR/compliance

I want a production-style but assignment-friendly AWS design using mostly free-tier-safe services.
```

## AI Output Summary

The AI broke the assignment into:
- networking
- compute
- database
- IAM/security
- observability
- deployment
- compliance

It suggested:
- VPC with public/private subnets
- EC2-based deployment
- private RDS
- IAM isolation
- CloudWatch alarms
- Secrets Manager
- Terraform modules

## What I Changed

- Added stricter tenant isolation explanations.
- Added onboarding/offboarding lifecycle planning.
- Added incident response requirements.
- Focused the design specifically around the three required tenant types:
  - Companies
  - Bureaus
  - Employees

## Why

The original breakdown was generic cloud architecture guidance. I adapted it specifically for the assignment’s payroll and multi-tenant requirements.

---

# Interaction 2 — Multi-Tenancy Architecture

## Prompt

```text
Explain the pros and cons of:
- shared schema
- schema-per-tenant
- database-per-tenant

for a payroll application storing highly sensitive employee information.

I need a realistic choice for an assignment using AWS free-tier-compatible infrastructure.
```

## AI Output Summary

The AI recommended schema-per-tenant as a balance between:
- isolation
- operational simplicity
- cost

It explained that database-per-tenant provides stronger isolation but increases operational overhead and cost.

## What I Changed

- Added PostgreSQL `search_path` explanation.
- Added JWT-based tenant context propagation.
- Added explanation that tenant_id is never accepted directly from request payloads.
- Added infrastructure-level tenant isolation using IAM and S3 policies.

## Why

I wanted the design to show layered security instead of relying only on application filtering.

---

# Interaction 3 — VPC and Network Design

## Prompt

```text
Design a secure AWS VPC architecture for:
- public ALB
- private EC2 instances
- private RDS
- NAT gateway
- separate security groups
- multi-AZ deployment

The platform stores payroll and employee data.
```

## AI Output Summary

The AI suggested:
- public/private subnet separation
- ALB in public subnets
- EC2 and RDS in private subnets
- NAT gateway for outbound internet access
- security group separation

## What I Changed

- Added separate EC2 instances for:
  - Company portal
  - Bureau portal
  - Employee portal
- Added IMDSv2 enforcement.
- Added SSM Session Manager instead of SSH access.
- Added explanation of NACL usage as defence-in-depth.

## Why

I wanted the architecture to reflect stronger operational security practices and reduce management attack surface.

---

# Interaction 4 — IAM and S3 Isolation

## Prompt

```text
How can I enforce strict tenant isolation in S3 using IAM roles and bucket policies?

I want:
- explicit deny
- defence in depth
- separate access for company, bureau, and employee users
```

## AI Output Summary

The AI suggested:
- S3 prefix isolation
- IAM role separation
- deny-based access controls

## What I Changed

- Added both identity-based IAM policies and resource-based bucket policies.
- Added explicit deny examples.
- Added read-only employee access model.
- Added explanation of why explicit deny is safer than relying on implicit deny.

## Why

I wanted infrastructure-level protections even if application logic failed.

---

# Interaction 5 — Secrets Management

## Prompt

```text
What is the best AWS-native way to handle:
- database passwords
- JWT signing keys
- application secrets

without hardcoding credentials or exposing them in CI/CD?
```

## AI Output Summary

The AI suggested:
- AWS Secrets Manager
- SSM Parameter Store
- runtime secret retrieval through IAM roles

## What I Changed

- Split sensitive and non-sensitive configuration:
  - Secrets Manager for secrets
  - Parameter Store for operational config
- Added documentation for where secrets should never appear.
- Added runtime retrieval explanation for EC2 instances.

## Why

The original response was generic. I adapted it specifically to match the assignment’s security requirements and repository structure.

---

# Interaction 6 — CI/CD Pipeline Design

## Prompt

```text
Design a GitHub Actions pipeline that:
- runs on push to main
- builds a Docker application
- deploys to EC2
- avoids exposing AWS credentials
- does not require ECR
- avoids SSH access
- supports separate deployments for multiple teams/services
```

## AI Output Summary

The AI suggested:
- GitHub Actions workflows
- OIDC federation
- SSM Run Command deployment
- Docker image artifact handling

## What I Changed

- Split deployments into:
  - deploy-company
  - deploy-bureau
  - deploy-employee
- Added explanation of independent deployment paths.
- Avoided long-lived IAM access keys entirely.
- Used SSM instead of SSH-based deployment.

## Why

I wanted the pipeline structure to resemble a realistic platform engineering deployment model.

---

# Interaction 7 — Terraform Repository Structure

## Prompt

```text
Suggest a clean Terraform repository structure for:
- VPC
- EC2
- RDS
- IAM
- S3
- monitoring
- reusable modules
```

## AI Output Summary

The AI suggested a modular Terraform layout with reusable modules.

## What I Changed

- Adjusted the module separation for:
  - networking
  - IAM
  - monitoring
  - compute
- Added environment-specific tfvars structure.
- Added operational scripts for:
  - onboarding
  - offboarding
  - GDPR erasure
  - secret bootstrapping

## Why

I wanted the repository to remain readable while still reflecting a realistic infrastructure layout.

---

# Interaction 8 — Terraform Validation and Cleanup

## Prompt

```text
I am getting issues while wiring Terraform modules and outputs for EC2, IAM roles, and monitoring resources.

How should I structure outputs and dependencies cleanly without creating unnecessary coupling?
```

## AI Output Summary

The AI suggested:
- cleaner module outputs
- reducing direct inter-module references
- using variables and outputs consistently

## What I Changed

- Simplified module output relationships.
- Reduced unnecessary hardcoded references.
- Reorganized some variable passing between modules.
- Standardized naming conventions across modules.

## Why

The initial structure became harder to follow as more modules were added.

---

# Interaction 9 — Incident Response Runbook

## Prompt

```text
Write a realistic incident response runbook for an RDS database accidentally becoming publicly accessible.

Include:
- detection
- investigation
- remediation
- recovery
- compliance considerations
```

## AI Output Summary

The AI suggested:
- CloudTrail investigation
- AWS CLI remediation
- CloudWatch alarms
- immediate containment steps

## What I Changed

- Added UK GDPR breach implications.
- Added severity classification.
- Added VPC Flow Logs investigation steps.
- Added credential rotation steps.
- Added SCP hardening recommendations.
- Added post-incident review process.

## Why

I wanted the runbook to reflect both operational and compliance responsibilities, not just technical remediation.

---

# Interaction 10 — GDPR and Compliance

## Prompt

```text
What AWS-native controls help support UK GDPR compliance for a payroll platform storing employee PII and banking information?
```

## AI Output Summary

The AI suggested:
- encryption at rest
- encryption in transit
- CloudTrail
- Config rules
- regional restrictions

## What I Changed

- Added detailed right-to-erasure handling.
- Added retention explanations for payroll records.
- Added data residency discussion around eu-west-2.
- Added separation between operational logs and payroll data retention.

## Why

The assignment specifically focused on UK payroll and employee data, so I expanded the compliance discussion beyond generic cloud guidance.

---

# Interaction 11 — Architecture Diagram

## Prompt

```text
Help me structure an AWS architecture diagram showing:
- ALB
- public/private subnets
- tenant EC2 instances
- private RDS
- S3
- Secrets Manager
- CloudWatch
- tenant isolation boundaries
- security layers
```

## AI Output Summary

The AI suggested the overall resource placement and relationship flow.

## What I Changed

- Refined the diagram layout to better communicate:
  - traffic flow
  - tenant isolation
  - layered security
  - monitoring integration
- Added security annotations and operational notes.
- Added color separation between tenant types.

## Why

I wanted the diagram to communicate architectural intent clearly instead of only listing AWS resources.

---

# Interaction 12 — README and Documentation Review

## Prompt

```text
Review my README structure for a DevOps assignment.

I want it to:
- explain architectural decisions
- explain trade-offs
- justify security choices
- remain readable for reviewers
```

## AI Output Summary

The AI suggested:
- structured sections
- clearer operational explanations
- trade-off documentation
- stronger security justification

## What I Changed

- Expanded explanations around:
  - defence-in-depth
  - tenant isolation
  - CI/CD decisions
  - monitoring
  - compliance
- Added detailed operational reasoning instead of only listing resources.

## Why

I wanted the README to reflect engineering reasoning rather than functioning only as deployment documentation.

---

# Validation and Manual Review

All AI-generated suggestions were manually reviewed before inclusion.

I specifically validated:
- assignment requirement coverage
- AWS service alignment with the assignment constraints
- consistency between Terraform, README, and architecture design
- IAM least-privilege approach
- secure networking practices
- deployment flow consistency

Some AI suggestions were intentionally simplified or rejected when they:
- introduced unnecessary complexity
- depended on services outside the assignment scope
- reduced maintainability
- conflicted with the intended architecture

---

# Reflection

AI significantly accelerated:
- brainstorming
- documentation drafting
- security review
- architecture iteration
- Terraform structure planning

However, engineering judgment was still required to:
- evaluate trade-offs
- simplify overly complex suggestions
- maintain consistency across the repository
- align security controls across layers
- adapt generic recommendations into a coherent payroll-platform architecture

I treated AI as an engineering assistant for drafting, review, and research — not as a replacement for technical decision-making.
