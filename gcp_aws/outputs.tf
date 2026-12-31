output "origin_sa_email" {
  description = "New origin SA that issues the ID token for AWS."
  value       = google_service_account.origin_aws.email
}

output "origin_sa_unique_id" {
  description = "Unique ID of the new origin SA (used in the WIF provider condition and in the AWS role trust policy)."
  value       = google_service_account.origin_aws.unique_id
}

output "wif_audience" {
  description = "WIF provider audience (used in the ID token and in the AWS trust policy)."
  value       = local.wif_audience
}

output "wif_principal" {
  description = "WIF principal resulting from the new origin SA token."
  value       = local.wif_principal
}

output "aws_admin_role_arn" {
  description = "ARN of the AWS role assumed via WIF (with EC2 permissions)."
  value       = aws_iam_role.gcp_admin.arn
}

output "aws_runner_role_arn" {
  description = "ARN of the runtime role attached to EC2 instances."
  value       = aws_iam_role.ec2_runner.arn
}

output "aws_runner_instance_profile_name" {
  description = "Name of the instance profile attached to EC2 instances."
  value       = aws_iam_instance_profile.ec2_runner.name
}

output "aws_test_ami_id" {
  description = "Latest Amazon Linux 2023 AMI for testing."
  value       = data.aws_ssm_parameter.al2023_ami.value
  sensitive   = true
}

output "aws_credential_process_path" {
  description = "Path to the credential_process script for the AWS CLI."
  value       = abspath("${path.module}/scripts/aws-credential-process.sh")
}

output "origin_token_command" {
  description = "Command to manually generate the new origin SA ID token."
  value = join(" ", [
    "gcloud auth print-identity-token",
    "--account=${var.operator_gcloud_account}",
    "--impersonate-service-account=${google_service_account.origin_aws.email}",
    "--audiences='${local.wif_audience}'",
  ])
}

output "aws_profile_config" {
  description = "Block to add to ~/.aws/config to use the role via credential_process."
  value       = <<-EOT
    [profile ${var.aws_admin_role_name}]
    credential_process = ${abspath("${path.module}/scripts/aws-credential-process.sh")}
    region = ${var.aws_region}
  EOT
}

output "test_run_instances_command" {
  description = "Test command that creates an EC2 instance in the destination using the role assumed via WIF."
  sensitive   = true
  value = join(" ", [
    "AWS_PROFILE=${var.aws_admin_role_name} aws ec2 run-instances",
    "--image-id ${data.aws_ssm_parameter.al2023_ami.value}",
    "--instance-type ${var.aws_instance_type}",
    "--iam-instance-profile Name=${aws_iam_instance_profile.ec2_runner.name}",
    "--tag-specifications 'ResourceType=instance,Tags=[{Key=Name,Value=wif-test}]'",
    "--region ${var.aws_region}",
  ])
}
