# IAM Operations Role Configuration
# Creates a role with EC2 full access that can be assumed by:
# 1. EC2 service (for instance profiles)
# 2. IAM users/roles in the same account
# 3. AWS Identity Center users (via condition)

# Operations role with EC2 full access
resource "aws_iam_role" "operations" {
  name = "operations"

  assume_role_policy = jsonencode({
    Version = "2012-10-17"
    Statement = [
      # Allow EC2 service to assume this role (for instance profiles)
      {
        Effect = "Allow"
        Principal = {
          Service = "ec2.amazonaws.com"
        }
        Action = "sts:AssumeRole"
      },
      # Allow IAM users/roles in same account to assume this role
      # Includes Identity Center users
      {
        Effect = "Allow"
        Principal = {
          AWS = ["arn:aws:iam::${data.aws_caller_identity.current.account_id}:root"]
        }
        Action = "sts:AssumeRole"
      }
    ]
  })
}

# Attach AWS managed policy for full EC2 access
# Includes permissions for: instances, volumes, snapshots, AMIs, security groups, etc.
resource "aws_iam_role_policy_attachment" "operations_ec2" {
  role       = aws_iam_role.operations.name
  policy_arn = "arn:aws:iam::aws:policy/AmazonEC2FullAccess"
}

# Service account IAM user for programmatic access
# This user has no direct permissions, only ability to assume the operations role
resource "aws_iam_user" "operations_service" {
  name = "terraform-user"
}

# Inline policy allowing service account to assume operations role
# Grants minimal permissions - only role assumption capability
resource "aws_iam_user_policy" "operations_service_assume" {
  name = "assume-operations-role"
  user = aws_iam_user.operations_service.name

  policy = jsonencode({
    Version = "2012-10-17"
    Statement = [
      {
        Effect = "Allow"
        Action = "sts:AssumeRole"
        Resource = aws_iam_role.operations.arn
      }
    ]
  })
}

# Access keys for service account programmatic access
# Secret key is marked as sensitive in outputs
resource "aws_iam_access_key" "operations_service" {
  user = aws_iam_user.operations_service.name
}

# Data source to get current AWS account ID
# Used in role trust policy and outputs
data "aws_caller_identity" "current" {}

# Terraform outputs for external consumption
output "operations_role_arn" {
  description = "ARN of the operations role for assumption"
  value       = aws_iam_role.operations.arn
}

output "service_account_access_key" {
  description = "Access key ID for the operations service account"
  value       = aws_iam_access_key.operations_service.id
}

output "service_account_secret_key" {
  description = "Secret access key for the operations service account"
  value       = aws_iam_access_key.operations_service.secret
  sensitive   = true
}
