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

override_resource {
  target = aws_cloudwatch_log_group.lambda
  values = {
    arn = "arn:aws:logs:us-east-1:123456789012:log-group:/aws/lambda/DeployomatNotificationLog"
  }
}

variables {
  deploy_sfn         = { arn = "arn:aws:states:us-east-1:123456789012:stateMachine:Deploy", name = "Deploy" }
  undeploy_sfn       = { arn = "arn:aws:states:us-east-1:123456789012:stateMachine:Undeploy", name = "Undeploy" }
  reader_account_ids = ["123456789012"]
}

run "reader_filters_on_the_log_group_arn" {
  # The policy reads the log group's ARN, so it only renders once the group
  # exists. The apply is targeted and the group overridden: nothing is created.
  command = apply

  plan_options {
    target = [data.aws_iam_policy_document.reader-policy]
  }

  # From 2027-04-26 AWS only honors a log group ARN for FilterLogEvents.
  assert {
    condition = length(setsubtract(
      [
        "arn:aws:logs:us-east-1:123456789012:log-group:/aws/lambda/DeployomatNotificationLog",
        "arn:aws:logs:us-east-1:123456789012:log-group:/aws/lambda/DeployomatNotificationLog:*",
      ],
      flatten([jsondecode(data.aws_iam_policy_document.reader-policy.json).Statement[0].Resource])
    )) == 0
    error_message = "The reader needs the log group ARN beside the log stream ARN."
  }
}

run "rule_matches_status_only_machines" {
  command = plan

  variables {
    status_only_machines = {
      deploy_sfn   = { arn = "arn:aws:states:us-east-1:123456789012:stateMachine:ZkDeploy", name = "ZkDeploy" }
      undeploy_sfn = { arn = "arn:aws:states:us-east-1:123456789012:stateMachine:ZkUndeploy", name = "ZkUndeploy" }
    }
  }

  assert {
    condition     = contains(jsondecode(aws_cloudwatch_event_rule.deploy-run.event_pattern).resources, { prefix = "arn:aws:states:us-east-1:123456789012:execution:ZkDeploy:" })
    error_message = "The rule must match the status-only machines' executions."
  }
}

run "rule_matches_update_events_only_with_status_only_machines" {
  command = plan

  variables {
    status_only_machines = {
      deploy_sfn   = { arn = "arn:aws:states:us-east-1:123456789012:stateMachine:ZkDeploy", name = "ZkDeploy" }
      undeploy_sfn = { arn = "arn:aws:states:us-east-1:123456789012:stateMachine:ZkUndeploy", name = "ZkUndeploy" }
    }
  }

  assert {
    condition     = contains(jsondecode(aws_cloudwatch_event_rule.deploy-run.event_pattern).source, "omat.deploy.update")
    error_message = "The rule must match update events when status-only machines are set."
  }
}

run "rule_ignores_update_events_by_default" {
  command = plan

  assert {
    condition     = !contains(jsondecode(aws_cloudwatch_event_rule.deploy-run.event_pattern).source, "omat.deploy.update")
    error_message = "Without status-only machines the rule must not match update events."
  }
}

run "lambda_env_names_match_the_handler" {
  command = plan

  variables {
    status_only_machines = {
      deploy_sfn   = { arn = "arn:aws:states:us-east-1:123456789012:stateMachine:ZkDeploy", name = "ZkDeploy" }
      undeploy_sfn = { arn = "arn:aws:states:us-east-1:123456789012:stateMachine:ZkUndeploy", name = "ZkUndeploy" }
    }
  }

  # src/notification_log.rb reads these names; the specs set ENV themselves, so only this checks the wiring.
  assert {
    condition     = aws_lambda_function.notification-log.environment[0].variables["STATUS_ONLY_DEPLOY_SFN_ARN"] == "arn:aws:states:us-east-1:123456789012:stateMachine:ZkDeploy"
    error_message = "The lambda's STATUS_ONLY_DEPLOY_SFN_ARN must carry the deploy ARN, under the name the handler reads."
  }
}
