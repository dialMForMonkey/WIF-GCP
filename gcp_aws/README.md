# GCP -> AWS federation (GCP SA assumes an AWS role)

Terraform integration, executed from the **local machine**, in which a new
service account in GCP project `<ORIGIN_GCP_PROJECT>` assumes an IAM role in AWS
account `<AWS_ACCOUNT_ID>` with permission to create/manage EC2 instances.

Nothing from the GCP -> GCP integration is reused: both the SA (`wif-origin-aws`)
and the WIF (`aws-dest-pool` / `aws-dest-oidc`) are new.

## Architecture

```
Local machine (gcloud)
  |  gcloud auth print-identity-token --impersonate-service-account=wif-origin-aws@...
  |  aud = //iam.googleapis.com/projects/<ORIGIN_PROJECT_NUMBER>/.../providers/aws-dest-oidc
  v
Google ID token (iss=https://accounts.google.com, sub=<wif-origin-aws unique_id>)
  |
  |  aws sts assume-role-with-web-identity
  v
AWS Role gcp-wif-ec2-admin (trust policy: Federated accounts.google.com)
  |  condition: accounts.google.com:oaud == <audience>
  |             accounts.google.com:sub  == <wif-origin-aws unique_id>
  |-- policy: ec2:RunInstances/Terminate/Describe*, ec2:CreateTags
  |-- iam:PassRole only for ec2-runner
  v
EC2 created with instance profile ec2-runner (runtime role without permissions)
```

> **Important:** AWS validates the Google ID token through the **native**
> `accounts.google.com` provider. Therefore there is **no**
> `aws_iam_openid_connect_provider` in the code (creating one for
> `accounts.google.com` would shadow the native provider and break validation).
> The WIF pool/provider in the origin GCP project (`aws-dest-pool` /
> `aws-dest-oidc`) is created with the same audience and the
> `assertion.sub == unique_id` condition of the SA, but the AWS role trust
> policy is what actually authorizes the AssumeRole.
>
> AWS claim mapping detail: `accounts.google.com:oaud` = `aud`,
> `accounts.google.com:aud` = `azp` (do not use for audience), and
> `accounts.google.com:sub` = `sub`.

## Resources created

**GCP origin (`<ORIGIN_GCP_PROJECT>`)**
- APIs `iam`, `iamcredentials` (if not enabled yet)
- SA `wif-origin-aws@<ORIGIN_GCP_PROJECT>.iam.gserviceaccount.com`
- WIF pool `aws-dest-pool` + OIDC provider `aws-dest-oidc`
- `roles/iam.serviceAccountTokenCreator` on `wif-origin-aws` for `user:<YOUR_EMAIL>`

**AWS (`<AWS_ACCOUNT_ID>`)**
- Role `gcp-wif-ec2-admin` with Google OIDC trust policy and EC2 policy + restricted `iam:PassRole`
- Role `ec2-runner` (trust `ec2.amazonaws.com`, no policies) + instance profile `ec2-runner`

## Prerequisites

- Terraform >= 1.5
- `gcloud` authenticated as `<YOUR_EMAIL>` (the script uses an explicit `--account`)
- Terraform ADC authenticated as a user with IAM/service usage permissions on the origin GCP project (`gcloud auth application-default login`)
- AWS credentials for account `<AWS_ACCOUNT_ID>` in `~/.aws` (the AWS provider is locked with `allowed_account_ids`)
- `jq` installed

## Step by step

### 1. Apply

```bash
cd <REPO_ROOT>/gcp_aws
terraform init
terraform fmt
terraform validate
terraform plan
terraform apply
```

### 2. Configure the AWS CLI profile with credential_process

The `aws-credential-process.sh` script **contains no account/project data**; it reads these variables from the environment or from a local file outside the repository (`~/.config/gcp-wif-aws.env`, or the path in `GCP_WIF_ENV_FILE`):

```bash
# ~/.config/gcp-wif-aws.env  (DO NOT version)
GCP_OPERATOR_ACCOUNT="<YOUR_EMAIL>"
GCP_ORIGIN_SA_EMAIL="wif-origin-aws@<ORIGIN_GCP_PROJECT>.iam.gserviceaccount.com"
GCP_WIF_AUDIENCE="//iam.googleapis.com/projects/<ORIGIN_PROJECT_NUMBER>/locations/global/workloadIdentityPools/aws-dest-pool/providers/aws-dest-oidc"
AWS_ROLE_ARN="arn:aws:iam::<AWS_ACCOUNT_ID>:role/gcp-wif-ec2-admin"
```

The values can also be exported in the shell; if any is missing, the script aborts with a message naming the variable. Then add to `~/.aws/config` (the `terraform output -raw aws_profile_config` output shows the ready block):

```ini
[profile gcp-wif-ec2-admin]
credential_process = <REPO_ROOT>/gcp_aws/scripts/aws-credential-process.sh
region = us-east-1
```

The script:
1. loads the variables from the environment (or from `~/.config/gcp-wif-aws.env`);
2. generates the `wif-origin-aws` ID token with the provider audience;
3. calls `aws sts assume-role-with-web-identity` for role `gcp-wif-ec2-admin`;
4. returns the temporary credentials in the `credential_process` format.

### 3. Test the assumed identity

```bash
AWS_PROFILE=gcp-wif-ec2-admin aws sts get-caller-identity
# must show Arn: arn:aws:sts::<AWS_ACCOUNT_ID>:assumed-role/gcp-wif-ec2-admin/...
```

### 4. Create an EC2 instance as the assumed role

```bash
terraform output -raw test_run_instances_command | bash
```

Or manually:

```bash
AWS_PROFILE=gcp-wif-ec2-admin aws ec2 run-instances \
  --image-id "$(terraform output -raw aws_test_ami_id)" \
  --instance-type t3.micro \
  --iam-instance-profile Name=ec2-runner \
  --tag-specifications 'ResourceType=instance,Tags=[{Key=Name,Value=wif-test}]' \
  --region us-east-1
```

### 5. Clean up the test EC2 instance

```bash
AWS_PROFILE=gcp-wif-ec2-admin aws ec2 describe-instances \
  --filters 'Name=tag:Name,Values=wif-test' 'Name=instance-state-name,Values=pending,running,stopped' \
  --query 'Reservations[].Instances[].InstanceId' --output text
AWS_PROFILE=gcp-wif-ec2-admin aws ec2 terminate-instances --instance-ids <INSTANCE_ID>
```

## Manual debug

```bash
# ID token for the new SA (valid for ~1h)
terraform output -raw origin_token_command

# Direct AssumeRole with the token
aws sts assume-role-with-web-identity \
  --role-arn "$(terraform output -raw aws_admin_role_arn)" \
  --role-session-name debug \
  --web-identity-token "$(gcloud auth print-identity-token \
      --account=<YOUR_EMAIL> \
      --impersonate-service-account=wif-origin-aws@<ORIGIN_GCP_PROJECT>.iam.gserviceaccount.com \
      --audiences="$(terraform output -raw wif_audience)")"
```

## Notes

- The active `gcloud` account can be any account: the script uses `--account=<YOUR_EMAIL>`
  to generate the token. `terraform apply`, however, uses the Google provider ADC and
  must be authenticated as a user with permission on the origin project.
- Role `gcp-wif-ec2-admin` only receives the EC2 permissions listed in `aws.tf`;
  if you need more (e.g. key pair, security group), adjust the policy.
- The created EC2 instance runs as `ec2-runner` (no permissions), not as the admin role.
