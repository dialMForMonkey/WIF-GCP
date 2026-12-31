# ---------------------------------------------------------------------------
# AWS: native federation with accounts.google.com (DO NOT create
# aws_iam_openid_connect_provider for accounts.google.com; AWS already has
# this provider built in and a custom provider would shadow it).
#
# Google ID token claims mapped by AWS:
#   accounts.google.com:oaud -> "aud" claim
#   accounts.google.com:aud  -> "azp" claim (do not use for audience)
#   accounts.google.com:sub  -> "sub" claim (SA unique_id)
# ---------------------------------------------------------------------------
data "aws_iam_policy_document" "gcp_admin_assume_role" {
  statement {
    sid     = "AllowGcpOriginSaAssumeRole"
    effect  = "Allow"
    actions = ["sts:AssumeRoleWithWebIdentity"]

    principals {
      type        = "Federated"
      identifiers = ["accounts.google.com"]
    }

    condition {
      test     = "StringEquals"
      variable = "accounts.google.com:oaud"
      values   = [local.wif_audience]
    }

    condition {
      test     = "StringEquals"
      variable = "accounts.google.com:sub"
      values   = [google_service_account.origin_aws.unique_id]
    }
  }
}

resource "aws_iam_role" "gcp_admin" {
  name                 = var.aws_admin_role_name
  description          = "Role assumed via WIF by the GCP SA ${google_service_account.origin_aws.email}"
  assume_role_policy   = data.aws_iam_policy_document.gcp_admin_assume_role.json
  max_session_duration = 3600
}

# ---------------------------------------------------------------------------
# EC2 runtime role (equivalent to vm-runner on the GCP side): no permissions
# ---------------------------------------------------------------------------
data "aws_iam_policy_document" "ec2_runner_assume_role" {
  statement {
    sid     = "AllowEc2AssumeRole"
    effect  = "Allow"
    actions = ["sts:AssumeRole"]

    principals {
      type        = "Service"
      identifiers = ["ec2.amazonaws.com"]
    }
  }
}

resource "aws_iam_role" "ec2_runner" {
  name               = var.aws_runner_role_name
  description        = "Runtime role attached to EC2 instances created by the role ${var.aws_admin_role_name}"
  assume_role_policy = data.aws_iam_policy_document.ec2_runner_assume_role.json
}

resource "aws_iam_instance_profile" "ec2_runner" {
  name = var.aws_runner_role_name
  role = aws_iam_role.ec2_runner.name
}

# ---------------------------------------------------------------------------
# Admin role permissions: create/manage EC2 and pass only the ec2-runner
# role to instances
# ---------------------------------------------------------------------------
data "aws_iam_policy_document" "gcp_admin_ec2" {
  statement {
    sid    = "Ec2ManageInstances"
    effect = "Allow"
    actions = [
      "ec2:RunInstances",
      "ec2:TerminateInstances",
      "ec2:DescribeInstances",
      "ec2:DescribeInstanceTypes",
      "ec2:DescribeImages",
      "ec2:DescribeSubnets",
      "ec2:DescribeSecurityGroups",
      "ec2:DescribeVpcs",
      "ec2:CreateTags",
    ]
    resources = ["*"]
  }

  statement {
    sid     = "PassOnlyEc2RunnerRole"
    effect  = "Allow"
    actions = ["iam:PassRole"]
    resources = [
      aws_iam_role.ec2_runner.arn,
      aws_iam_instance_profile.ec2_runner.arn,
    ]

    condition {
      test     = "StringEquals"
      variable = "iam:PassedToService"
      values   = ["ec2.amazonaws.com"]
    }
  }
}

resource "aws_iam_role_policy" "gcp_admin_ec2" {
  name   = "${var.aws_admin_role_name}-ec2"
  role   = aws_iam_role.gcp_admin.id
  policy = data.aws_iam_policy_document.gcp_admin_ec2.json
}

# Latest Amazon Linux 2023 AMI (public AWS parameter)
data "aws_ssm_parameter" "al2023_ami" {
  name = var.aws_ami_ssm_parameter
}
