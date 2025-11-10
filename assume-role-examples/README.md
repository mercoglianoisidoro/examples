# IAM Operations Role Setup

## Introduction

This Terraform configuration implements a secure IAM architecture for EC2 operations management. It creates a centralized `operations` role with full EC2 permissions that can be assumed by different types of users and services, following AWS security best practices.

The setup provides three access patterns:
- **Service Account Access**: Programmatic access via IAM user with role assumption
- **Identity Center Access**: Console access for federated users
- **EC2 Instance Access**: Direct role assignment to EC2 instances via instance profiles

This approach eliminates the need for long-lived access keys with broad permissions, instead using temporary credentials through role assumption.

## Overview
Creates an IAM role called `operations` with full EC2 permissions, a service account that can assume this role, and prepares for AWS Identity Center user access.

## Architecture Diagram

```mermaid
graph TB
    subgraph "AWS Account"
        subgraph "IAM Resources"
            OR[Operations Role<br/>EC2 Full Access]
            SA[Service Account<br/>operations-service]
            AK[Access Keys]
        end
        
        subgraph "EC2 Service"
            EC2[EC2 Instances]
        end
        
        subgraph "Identity Center"
            PS[Permission Set<br/>AssumeRole Policy]
            USER[User: isidoro]
        end
    end
    
    SA -->|sts:AssumeRole| OR
    SA --> AK
    EC2 -->|Instance Profile| OR
    USER -->|Via Permission Set| PS
    PS -->|sts:AssumeRole| OR
    OR -->|EC2 Actions| EC2
```

## Access Flow Diagram

```mermaid
sequenceDiagram
    participant U as User/Service
    participant SA as Service Account
    participant IC as Identity Center
    participant STS as AWS STS
    participant OR as Operations Role
    participant EC2 as EC2 Service

    Note over U,EC2: Service Account Flow
    U->>SA: Use Access Keys
    SA->>STS: AssumeRole(operations)
    STS->>OR: Validate permissions
    OR->>STS: Return temporary credentials
    STS->>SA: Temporary credentials
    SA->>EC2: EC2 API calls

    Note over U,EC2: Identity Center Flow
    U->>IC: Login via SSO
    IC->>STS: AssumeRole(operations)
    STS->>OR: Validate permissions
    OR->>STS: Return temporary credentials
    STS->>IC: Temporary credentials
    IC->>EC2: EC2 API calls via console
```

## Resources Created

### IAM Role: `operations`
- **Name**: `operations`
- **Permissions**: Full EC2 access via `AmazonEC2FullAccess` managed policy
- **Can be assumed by**:
  - EC2 service (for EC2 instance profiles)
  - IAM users/roles in the same account
  - AWS Identity Center users (with proper permission set)

### Service Account: `operations-service`
- **Type**: IAM user
- **Purpose**: Programmatic access to assume the operations role
- **Permissions**: Can assume the `operations` role only
- **Outputs**: Access key ID and secret access key

## Usage

### Deploy Infrastructure
```bash
terraform init
terraform plan
terraform apply
```

### Service Account Impersonation
To impersonate the service account created by Terraform and assume the operations role:

1. **Set service account credentials from Terraform outputs:**
   ```bash
   # Export service account credentials
   export AWS_ACCESS_KEY_ID=$(terraform output -raw service_account_access_key)
   export AWS_SECRET_ACCESS_KEY=$(terraform output -raw service_account_secret_key)
   unset AWS_SESSION_TOKEN

   # Verify service account identity
   aws sts get-caller-identity
   ```

2. **Assume the operations role using service account:**
   ```bash
   # Assume operations role and export temporary credentials
   eval $(aws sts assume-role \
     --role-arn $(terraform output -raw operations_role_arn) \
     --role-session-name service-account-operations \
     --query 'Credentials.[AccessKeyId,SecretAccessKey,SessionToken]' \
     --output text | awk '{print "export AWS_ACCESS_KEY_ID="$1"; export AWS_SECRET_ACCESS_KEY="$2"; export AWS_SESSION_TOKEN="$3}')

   # Verify operations role assumption
   aws sts get-caller-identity
   ```

3. **One-liner script to switch to operations role:**
   ```bash
   # Complete script using Terraform outputs
   export AWS_ACCESS_KEY_ID=$(terraform output -raw service_account_access_key) && \
   export AWS_SECRET_ACCESS_KEY=$(terraform output -raw service_account_secret_key) && \
   unset AWS_SESSION_TOKEN && \
   eval $(aws sts assume-role --role-arn $(terraform output -raw operations_role_arn) --role-session-name service-operations --query 'Credentials.[AccessKeyId,SecretAccessKey,SessionToken]' --output text | awk '{print "export AWS_ACCESS_KEY_ID="$1"; export AWS_SECRET_ACCESS_KEY="$2"; export AWS_SESSION_TOKEN="$3}') && \
   aws sts get-caller-identity
   ```

This allows you to use the service account credentials to assume the operations role programmatically.

### Service Account Usage
1. Retrieve credentials:
   ```bash
   terraform output service_account_access_key
   terraform output -raw service_account_secret_key
   ```

2. Configure AWS CLI profile:
   ```bash
   aws configure set aws_access_key_id <access_key>
   aws configure set aws_secret_access_key <secret_key>
   aws configure set region <your_region>
   ```

3. Assume the operations role:
   ```bash
   aws sts assume-role \
     --role-arn $(terraform output -raw operations_role_arn) \
     --role-session-name operations-session
   ```

### Terraform Infrastructure Management
For Terraform to use the operations role for managing infrastructure:

1. **Configure AWS CLI profile with service account credentials:**
   ```bash
   aws configure set aws_access_key_id $(terraform output -raw service_account_access_key)
   aws configure set aws_secret_access_key $(terraform output -raw service_account_secret_key)
   aws configure set region <your_region>
   ```

2. **Configure Terraform to assume the operations role:**
   ```hcl
   # Add to your Terraform configuration
   provider "aws" {
     assume_role {
       role_arn     = "arn:aws:iam::<account-id>:role/operations"
       session_name = "terraform-session"
     }
   }
   ```

3. **Alternative: Use AWS CLI profile with role assumption:**
   ```bash
   # Create AWS CLI profile that assumes the role
   aws configure set role_arn arn:aws:iam::<account-id>:role/operations --profile terraform
   aws configure set source_profile default --profile terraform
   
   # Use profile with Terraform
   export AWS_PROFILE=terraform
   terraform plan
   ```

This allows Terraform to perform EC2 operations using temporary credentials from the operations role instead of long-lived access keys.

### Identity Center User Setup
For user `<user>@<domain>.com` to access the operations role:

```mermaid
flowchart LR
    A[User logs into Identity Center] --> B[Switch Role in Console]
    B --> C[Enter Role ARN]
    C --> D[Access EC2 with Operations Role]
    
    style A fill:#e1f5fe
    style D fill:#c8e6c9
```

**Step-by-step instructions:**

1. **Log into AWS console** via Identity Center at your organization's SSO URL

2. **Switch to the operations role:**
   
   **Via AWS Console:**
   - In the AWS console, click your username in the top-right corner
   - Select "Switch Role"
   - Enter the following details:
     - **Account**: `<account-id>`
     - **Role**: `operations`
     - **Display Name**: `Operations Role` (optional)
   - Click "Switch Role"

   **Via AWS CLI:**
   ```bash
   # Assume role and export credentials in one command
   eval $(aws sts assume-role --role-arn arn:aws:iam::<account-id>:role/operations --role-session-name <user>-operations-session --query 'Credentials.[AccessKeyId,SecretAccessKey,SessionToken]' --output text | awk '{print "export AWS_ACCESS_KEY_ID="$1"; export AWS_SECRET_ACCESS_KEY="$2"; export AWS_SESSION_TOKEN="$3}')

   # Verify role assumption
   aws sts get-caller-identity
   ```

3. **Verify access**: You should now see "Operations Role" in the top-right corner and have full EC2 permissions

4. **Alternative method using role ARN:**
   - Use this direct link format: `https://signin.aws.amazon.com/switchrole?account=<account-id>&roleName=operations&displayName=Operations`
   - Or manually enter the full ARN: `arn:aws:iam::<account-id>:role/operations`

**No additional permission set configuration needed** - the role trust policy allows any Identity Center user in the account to assume it.

## Best Practices and Recommendations

### Security Improvements
- **Replace broad permissions**: Consider replacing `AmazonEC2FullAccess` with custom policies limiting to specific actions needed
- **Add MFA requirement**: Require multi-factor authentication for sensitive operations:
  ```json
  "Condition": {
    "Bool": {
      "aws:MultiFactorAuthPresent": "true"
    }
  }
  ```
- **Implement IP restrictions**: Limit access to specific IP ranges or VPCs
- **Add time-based access**: Use condition keys to restrict access to business hours
- **Resource-based conditions**: Limit operations to specific VPCs, regions, or tagged resources

### Operational Improvements
- **Resource tagging**: Implement consistent tagging strategy for cost allocation and governance
- **Session duration limits**: Reduce max session duration for temporary credentials
- **Monitoring and logging**: Enable CloudTrail logging for role assumption and EC2 operations
- **Regular access reviews**: Periodically review who has access to assume the operations role
- **Separate environments**: Use different roles for dev/staging/production environments

### Production Considerations
- **Least privilege principle**: Grant only the minimum EC2 permissions required for operations
- **Break glass access**: Implement emergency access procedures with additional approval workflows
- **Automation over manual access**: Prefer automated systems (CI/CD, Lambda) over human access where possible
- **Credential rotation**: Regularly rotate service account access keys
- **Cross-account access**: Consider using cross-account roles instead of IAM users for better isolation

### Example Custom EC2 Policy
Replace `AmazonEC2FullAccess` with a more restrictive policy:
```json
{
  "Version": "2012-10-17",
  "Statement": [
    {
      "Effect": "Allow",
      "Action": [
        "ec2:DescribeInstances",
        "ec2:DescribeImages",
        "ec2:DescribeSecurityGroups",
        "ec2:DescribeVpcs",
        "ec2:StartInstances",
        "ec2:StopInstances",
        "ec2:RebootInstances"
      ],
      "Resource": "*"
    },
    {
      "Effect": "Allow",
      "Action": [
        "ec2:TerminateInstances"
      ],
      "Resource": "*",
      "Condition": {
        "StringEquals": {
          "ec2:ResourceTag/Environment": ["dev", "staging"]
        }
      }
    }
  ]
}
```

## Security Notes
- Service account has minimal permissions (only role assumption)
- Operations role uses condition-based access for Identity Center users
- Access keys are marked as sensitive in Terraform outputs
- Role session duration defaults to AWS limits (1 hour for programmatic, 12 hours for console)

## Outputs
- `operations_role_arn`: ARN of the operations role
- `service_account_access_key`: Access key for the service account
- `service_account_secret_key`: Secret key for the service account (sensitive)
