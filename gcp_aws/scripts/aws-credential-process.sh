#!/usr/bin/env bash
# AWS CLI credential_process:
#   1. gets a Google ID token for the origin SA (via gcloud impersonation)
#   2. exchanges the token for temporary AWS role credentials via
#      sts:AssumeRoleWithWebIdentity (native accounts.google.com federation)
#   3. outputs the JSON expected by credential_process
#
# No account/project/email data is hardcoded in this script.
# Configure via environment variables or a local file OUTSIDE the repository
# (default: ~/.config/gcp-wif-aws.env), for example:
#
#   GCP_OPERATOR_ACCOUNT="<YOUR_EMAIL>"
#   GCP_ORIGIN_SA_EMAIL="wif-origin-aws@<ORIGIN_GCP_PROJECT>.iam.gserviceaccount.com"
#   GCP_WIF_AUDIENCE="//iam.googleapis.com/projects/<ORIGIN_PROJECT_NUMBER>/locations/global/workloadIdentityPools/aws-dest-pool/providers/aws-dest-oidc"
#   AWS_ROLE_ARN="arn:aws:iam::<AWS_ACCOUNT_ID>:role/gcp-wif-ec2-admin"
set -euo pipefail

ENV_FILE="${GCP_WIF_ENV_FILE:-$HOME/.config/gcp-wif-aws.env}"
if [[ -f "${ENV_FILE}" ]]; then
  set -a
  # shellcheck disable=SC1090
  source "${ENV_FILE}"
  set +a
fi

: "${GCP_OPERATOR_ACCOUNT:?set GCP_OPERATOR_ACCOUNT in the environment or in ${ENV_FILE}}"
: "${GCP_ORIGIN_SA_EMAIL:?set GCP_ORIGIN_SA_EMAIL in the environment or in ${ENV_FILE}}"
: "${GCP_WIF_AUDIENCE:?set GCP_WIF_AUDIENCE in the environment or in ${ENV_FILE}}"
: "${AWS_ROLE_ARN:?set AWS_ROLE_ARN in the environment or in ${ENV_FILE}}"

GCLOUD_ACCOUNT="${GCP_OPERATOR_ACCOUNT}"
SA_EMAIL="${GCP_ORIGIN_SA_EMAIL}"
AUDIENCE="${GCP_WIF_AUDIENCE}"
ROLE_ARN="${AWS_ROLE_ARN}"
ROLE_SESSION_NAME="${AWS_ROLE_SESSION_NAME:-gcp-wif-$(date +%s)}"
AWS_CLI_REGION="${AWS_REGION:-us-east-1}"

# Avoid recursion: the AWS CLI calls this script as the credential_process of
# a profile; the inner STS call must not inherit that profile.
unset AWS_PROFILE AWS_DEFAULT_PROFILE AWS_ACCESS_KEY_ID AWS_SECRET_ACCESS_KEY \
  AWS_SESSION_TOKEN AWS_SECURITY_TOKEN AWS_CREDENTIAL_EXPIRATION

id_token="$(gcloud auth print-identity-token \
  --account="${GCLOUD_ACCOUNT}" \
  --impersonate-service-account="${SA_EMAIL}" \
  --audiences="${AUDIENCE}")"

aws --region "${AWS_CLI_REGION}" sts assume-role-with-web-identity \
  --role-arn "${ROLE_ARN}" \
  --role-session-name "${ROLE_SESSION_NAME}" \
  --web-identity-token "${id_token}" \
  --output json |
  jq '{
    Version: 1,
    AccessKeyId: .Credentials.AccessKeyId,
    SecretAccessKey: .Credentials.SecretAccessKey,
    SessionToken: .Credentials.SessionToken,
    Expiration: .Credentials.Expiration
  }'
