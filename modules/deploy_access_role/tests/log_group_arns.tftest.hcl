# Run from the module directory with terraform 1.7 or later:
#   terraform init -backend=false && terraform test
#
# Fake credentials: the policy documents are rendered locally, so nothing here
# calls AWS.
provider "aws" {
  region                      = "us-east-1"
  access_key                  = "test"
  secret_key                  = "test"
  skip_credentials_validation = true
  skip_metadata_api_check     = true
  skip_requesting_account_id  = true
}

override_data {
  target = data.aws_caller_identity.current
  values = {
    id         = "123456789012"
    account_id = "123456789012"
  }
}

variables {
  ci_cd_account_ids = ["123456789012"]
}

run "filter_log_events_on_log_group_arns" {
  command = plan

  # From 2027-04-26 AWS only honors a log group ARN for FilterLogEvents.
  assert {
    condition = length(setsubtract(
      [
        "arn:aws:logs:*:*:log-group:/teak/server/$${aws:PrincipalTag/Environment}/service/$${aws:PrincipalTag/ServiceLogName}",
        "arn:aws:logs:*:*:log-group:/teak/server/$${aws:PrincipalTag/Environment}/service/$${aws:PrincipalTag/ServiceLogName}/*",
        "arn:aws:logs:*:*:log-group:/teak/server/$${aws:PrincipalTag/Environment}/service/$${aws:PrincipalTag/ServiceLogName}:log-stream:",
        "arn:aws:logs:*:*:log-group:/teak/server/$${aws:PrincipalTag/Environment}/service/$${aws:PrincipalTag/ServiceLogName}/*:log-stream:",
      ],
      one([for s in jsondecode(data.aws_iam_policy_document.allow-deploy.json).Statement : flatten([s.Resource]) if contains(flatten([s.Action]), "logs:FilterLogEvents")])
    )) == 0
    error_message = "FilterLogEvents needs the log group ARNs beside the log stream ARNs."
  }

  assert {
    condition     = length(replace(data.aws_iam_policy_document.allow-deploy.json, "/\\s/", "")) <= 6144
    error_message = "The policy is over the IAM managed policy size limit."
  }
}
