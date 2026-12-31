variable "origin_project_id" {
  description = "Origin GCP project ID (where this integration's SA and WIF live)."
  type        = string
}

variable "origin_project_number" {
  description = "Origin GCP project number."
  type        = string
}

variable "region" {
  description = "Default region for the Google provider."
  type        = string
}

variable "origin_sa_id" {
  description = "Account ID of the NEW origin service account for the AWS integration."
  type        = string
}

variable "wif_pool_id" {
  description = "ID of the NEW Workload Identity Pool in the origin project."
  type        = string
}

variable "wif_provider_id" {
  description = "ID of the NEW OIDC provider for the pool in the origin project."
  type        = string
}

variable "origin_operator" {
  description = "Identity allowed to generate ID tokens for the origin SA (e.g. user:you@domain.com)."
  type        = string
}

variable "operator_gcloud_account" {
  description = "Account used by the gcloud CLI in the credential_process script (needs tokenCreator on the origin SA)."
  type        = string
}

variable "aws_account_id" {
  description = "Destination AWS account ID."
  type        = string

}

variable "aws_region" {
  description = "AWS region for the resources and for the test EC2 instance."
  type        = string
  default     = "us-east-1"
}

variable "aws_admin_role_name" {
  description = "Name of the AWS role assumed via WIF (with permission to create/manage EC2)."
  type        = string
  default     = "gcp-wif-ec2-admin"
}

variable "aws_runner_role_name" {
  description = "Name of the runtime role/instance profile attached to created EC2 instances."
  type        = string
  default     = "ec2-runner"
}

variable "aws_instance_type" {
  description = "EC2 instance type used in the test command."
  type        = string
  default     = "t3.micro"
}

variable "aws_ami_ssm_parameter" {
  description = "Public SSM parameter with the latest Amazon Linux 2023 AMI."
  type        = string
  default     = "/aws/service/ami-amazon-linux-latest/al2023-ami-kernel-default-x86_64"
}
