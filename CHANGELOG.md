## Unreleased

BUG FIXES:

* A deploy points the clone's customized-metric scaling policies at the clone. Before, an `AutoScalingGroupName` dimension naming the template group was copied as is, so the live group scaled on the template's metrics. Covers simple metrics and metric math; predefined metrics and other dimensions are unchanged. Each deploy re-creates the live group's policies, so the first deploy on this version fixes existing groups.

## 0.5.5

FEATURES:

* `notification_log` takes `status_only_machines`, the state machines of a deployomat that sends no deploy events of its own (ZkDeployomat). Their runs are logged from status changes, `started` and each step's update line included (`update_event`).

## 0.5.4

UPGRADE NOTES:

* A deploy now replaces each live listener rule's conditions with its exemplar rule's (the rule at priority + 40,000). Before upgrading, compare the two. Any existing difference, whichever rule was changed, resolves to the exemplar's conditions on the next deploy, including an exemplar change that never reached the live rule. To keep a change that is only on the live rule, make it on the exemplar rule first.

BUG FIXES:

* A change to the exemplar rule's conditions reaches the live rule on the next deploy. Before, only the first deploy copied them. The new conditions apply as the deploy starts, while the previous version still takes all traffic, and a cancelled or rolled back deploy does not restore the old ones. To go back, restore the old conditions on the exemplar rule and deploy again.

## 0.5.3

BUG FIXES:

* `deploy_access_role` and the `notification_log` reader policy now also grant `logs:FilterLogEvents` on log group ARNs with no `:*` or `:log-stream:` suffix. An AWS Health notice says that from 2027-04-26 group-level actions need that form. Upgrade before then, or expect those log reads to be denied.
* A deploy aborted by a manual cancel says "Deploy was cancelled." instead of "Deploy was cancelled due to a superseding deploy.". The superseding wording stays for a deploy a newer deploy's cancel superseded.
* The `Error` on an aborted deploy's Step Functions output is now a list, as it already was on deploy events. It was a plain string on the cancelled-deploy endings.

## 0.5.2

BUG FIXES:

* A deploy that loses the deploy lock to another deploy's cancel ends `aborted` ("cancelled due to a superseding deploy"), not `failed` with a raw `ConditionalCheckFailedException`. The cancel state machine ends `deploy_aborted` the same way when it loses the lock.

## 0.5.1

UPGRADE NOTES:

* Release `deployomat`, `notification_log` and `slack_notifier` from this version together, or you lose started lines for cancels and undeploys or get them twice.

ENHANCEMENTS:

* Undeploys and cancels put their own events the way a deploy does (`kind` `undeploy` or `cancel`). A cancel that a deploy or undeploy started puts nothing. The cancel and undeploy state machines gain a `Report` step.
* `notification_log` and `slack_notifier` report cancels and undeploys from those events, with the same status-event backstop as deploys. Slack no longer posts a line for a cancel that a deploy or undeploy started. Message text is unchanged.
* `slack_notifier` takes `forward_phases` (default `["started"]`; add `"progress"` for step lines). An `unknown` ending reads "Ended with an unrecognised result".
* CheckHealthy, Coalesce and Bake put `progress` events. Slack posts them only with `"progress"` in `forward_phases`.

BUG FIXES:

* `slack_notifier` raises when Slack answers 200 with `ok: false`, so the failure shows in the Lambda's errors.

## 0.5.0

ENHANCEMENTS:

* `deployomat` can put its own deploy events on the default EventBridge bus (source `omat.deployomat`, detail-type `Deployomat Deploy`, new `deploy_event` output). The detail is a `teak.deploy.notification/1` with the deployed AMI and all its tags (`ami_tags`). The Lambda role gains `ec2:DescribeImages`, because only the AMI's owner sees its tags, and `events:PutEvents` on the default bus for that source only.
* A deploy puts a `started` event once it has resolved its AMI, and a finished event (`completed`, `failed`, `aborted`) from the step that ended the run, or from a new `Report` step after a rollback. Each event names the `step` that put it and that step's `status`. Rollout also puts a `progress` event after each traffic shift, with a free-form `progress` line ("Shifted 40% of traffic to the new ASG"). A run whose finished event landed ends with `"Reported": true` in its output, or, if it failed, with the error `Deployomat.Reported` instead of an unnamed failure. Nothing waits on the execution today, so no caller sees a difference. A started event that doesn't land has no backstop. See "Deploy events" in the module README.
* `notification_log` and `slack_notifier` report deploys from deployomat's own events (new `deploy_event` variable, defaulting to the deployomat module's names). A deploy's Step Functions status events are only a backstop: they're skipped when deployomat reported the run, and still reported for a timeout, a console stop, a crash, or a finished event that didn't land. Slack deploy messages name the AMI actually launched and the short `BuildCommit`, and Slack skips Rollout's `progress` events. Cancels and undeploys are unchanged.

UPGRADE NOTES:

* Release `deployomat`, `notification_log` and `slack_notifier` from this version together. A new reader beside an old deployomat drops every deploy's started line, since the reader skips `RUNNING` and the old deployomat doesn't put its own.

## 0.4.1

FEATURES:

* New `notification_log` module. It writes one structured notification (`teak.deploy.notification/1`) per deploy, cancel or undeploy transition to its own CloudWatch log group, and creates a role that can only read that group. It's the same EventBridge rule as `slack_notifier`, so both can run side by side. Cancels that a deploy or undeploy started are skipped, so a failed deploy is one finish line.

## 0.4.0

BREAKING CHANGES:

* The Lambda functions now run on the `ruby3.4` runtime (was `ruby2.7`). The `deployomat` and `slack_notifier` modules require AWS provider `>= 5.93`, the first release that accepts `ruby3.4`.
* A custom `slack_notifier` handler must now be Ruby 3.4 compatible.
* `DeployConfig.TrafficShiftPerStep` must now be greater than zero. A value of 0 used to pass validation and then sit at 0% traffic forever. `BakeTime`, `WaitPerStep` and `HealthTimeout` may still be 0.

BUG FIXES:

* A deploy that fails to clone its ASG no longer wedges the service. It now removes the new ASG and target group and clears `deploy_asg_name`, so the next deploy proceeds. This only blocked deploys using `OnConcurrentDeploy: fail`; the default `rollback` recovered on the next deploy. A row already stuck this way under `fail` still needs a cancel.
* Traffic weights are clamped to 0-100. A `TrafficShiftPerStep` that doesn't divide 100 used to overshoot on its last step, e.g. -20/120 for a step of 30.
* A deploy's health check now passes with more healthy instances than `MinHealthy`, instead of timing out and rolling back when the ASG scaled up during the wait.
* An undeploy that fails for a known reason (service not deployed, ASG missing) now reports its error. The state machine read it from the wrong path, which ended the run with a States runtime error instead.
* The undeploy condition now checks `deploy_asg_name`, so a deploy starting after undeploy reads the row fails the undeploy instead of racing it.
* The Slack notification for a cancel that failed because nothing was deploying no longer raises `NoMethodError`, so the alert is delivered.

## 0.3.11

v0.3.10 was never tagged on the remote, so this release also ships the 0.3.10 changes below and the Slack message format change.

ENHANCEMENTS:

* Allow AWS provider 6.x. The `aws` constraint is now `>= 3, < 7` in every module.
* Improved Slack notification message format for easier sorting and pairing of deployment messages. Messages now follow the pattern "Deploy ServiceName to Account: Status" instead of "Status deployment of ServiceName to Account" ([#5](https://github.com/GoCarrot/terraform-aws-deployomat/issues/5))

## 0.3.10

ENHANCEMENTS:

* Undeploy will now report failure if it was unable to process a requested undeploy because the service is not deployed or the AutoScaling Group could not be found.

## 0.3.9

ENHANCEMENTS:

* Add additional messaging around a deploy being cancelled for a superseding deploy.

## 0.3.8

ENHANCEMENTS:

* Permit AWS provider v5.

## 0.3.7

ENHANCEMENTS:

* Add elasticloadbalancing:AddTags IAM permission to deploy_access_role to comply with upcoming AWS security changes.

## 0.3.6

BUG FIXES:

* Actually retry ASG creation.

## 0.3.5

BUG FIXES:

* Fix exception when retrying ASG creation.

## 0.3.4

ENHANCEMENTS:

* Now supports AutoScaling Group metrics.

## 0.3.3

ENHANCEMENTS:

* Retry creating AutoScaling Group.

## 0.3.2

ENHANCEMENTS:

* Permit longer names for automatic undeployment rules to minimize conflicts.

## 0.3.1

BUG FIXES:

* Cancelling a deploy of a web service during its Bake period now correctly rolls back to the previous production deploy.

## 0.3.0

ENHANCEMENTS:

* Deploy, undeploy, and cancel now support services which have multiple load balancer rules directing traffic to them.

## 0.2.22

ENHANCEMENTS:

* Target group attributes (deregistration delay, stickiness, load balancing algorithm) are now supported.

## 0.2.21

BUG FIXES:

* Syntax error.

## 0.2.20

BUG FIXES:

* Limit length of target group name, but better.

## 0.2.19

BUG FIXES:

* Limit length of ASG/target group names to avoid naming conflicts.

## 0.2.18

BUG FIXES:

* Limit length of automatic undeploy rule name, but better.

## 0.2.17

BUG FIXES:

* Limit length of automatic undeploy rule name.

## 0.2.16

BUG FIXES:

* Fixed language for starting undeployment slack notification.
* Support external id when assuming roles ([#2](https://github.com/GoCarrot/terraform-aws-deployomat/pull/2))

SPECIAL THANKS:

* [@MrJoy](https://github.com/MrJoy)

## 0.2.15

ENHANCEMENTS:

* Slack notifier now supports custom update events.
* Slack notifier now optionally supports notifying on deploy cancels by setting the cancel_sfn input.

## 0.2.14

ENHANCEMENTS:

* Support multiple deployer roles.

## 0.2.13

ENHANCEMENTS:

* Updated IAM policies to allow Deployomat to read service logs for the service being deployed. This will be used by the Zookeeper Deployomat.

## 0.2.12

BUG FIXES:

* Resolve circular dependency introduced by 0.2.11 by splitting lambda related permissions into a separate policy.

## 0.2.11

BUG FIXES:

* Ensure that DeployomatStates IAM policy for DeployomatStates role is attached before attempting to create state machines with DeployomatStates states role.

## 0.2.10

ENHANCEMENTS:

* Now supports launch templates with tag specifications.

## 0.2.9

ENHANCEMENTS:

* Now supports JSON encoded lb_listener_arns parameters.

## 0.2.8

BUG FIXES:

* Fix exception updating default launch template version.

## 0.2.7

ENHANCEMENTS:

* Set the most recently deployed launch template version as the default launch template version.

## 0.2.6

ENHANCEMENTS:

* Nicely error on ASG clone failure and destroy target group if applicable.

## 0.2.5

ENHANCEMENTS:

* Add support for autoscaling groups with placement group configuration.

## 0.2.4

ENHANCEMENTS:

* Add support for "command" AMI Ids on deployment. Available commands are $name-prefix:{ami_name}, which will deploy the most recently created AMI prefixed with the given {ami_name}, and $launchtemplate:({version}|$Latest|$Default|$LatestMinus:{count}), which will either deploy the given launch template version, the $Latest launch template version, the $Default launch template version, or the $Latest launch template version minus {count}.

## 0.2.3

BUG FIXES:

* Ensure target group names are valid.

## 0.2.2

BUG FIXES:

* Fix deployment failure when there is no existing automatic undeploy. ABAC is hard y'all

## 0.2.1

BUG FIXES:

* Fix error when provisioning deploy_access_role if Service is not a default tag on the provider or var.tags includes a tag that is not a default tag on the provider.
* Fix error when provisioning meta_access_role if Service is not a default tag on the provider or var.tags includes a tag that is not a default tag on the provider.
* Fix error when provisioning deployer_role if var.tags includes a tag that is not a default tag on the provider.
* Fix error when provisioning slack_notifier if var.tags includes a tag that is not a default tag on the provider.
* Fix error when provisioning deployomat if Service or Environment is not a default tag on the provider or var.tags includes a tag that is not a default tag on the provider.
* Fix deployment failure when there is no existing automatic undeploy.

## 0.2.0

BREAKING CHANGES:

* deployer_role now requires an undeploy_sfn_arn input.
* slack_notifier now requires an undeploy_sfn input.

ENHANCEMENTS:

* Undeploy. Invoking the Undeploy state machine with a service name and account name will destroy _production_ assets of that service in the given account. Because this is potentially dangerous, undeploy requires a service deployment to opt in to undeployment by setting DeployConfig.AllowUndeploy to true on deployment, or by being deployed into an account whose environment is not "production". If DeployConfig.AllowUndeploy is explicitly set to false, services deployed in an account whose environment is not "production" also cannot be undeployed.
* Automatic Undeployment. Any service that can be undeployed can be deployed with DeployConfig.AutomaticUndeployMinutes set. Deployomat will automatically undeploy the service the specified number of minutes after a successful deploy with such a configuration.
* Nicely error out on deploy if the template ASG cannot be identified.
* Provide known errors to the Slack Notifer, which it now provides when a deployment fails for a known resason.

## 0.1.2

BUG FIXES:

* Fixed Config retrieving organization prefix from account prefix.

## 0.1.1

BUG FIXES:

* Fixed typo in Config#deploy_role_arn

## 0.1.0

BREAKING CHANGES:

* AccountName is no longer a valid input. Instead, you must provide AccountCanonicalSlug, which must be the canonical slug for an account managed by [Accountomat](https://github.com/GoCarrot/terraform-aws-accountomat).

ENHANCEMENTS:

* If SkipNotifications is true, still notify for failed deployments.

## 0.0.8

BUG FIXES:

* When cancelling a deploy, if listener_arns are configured but no rules are found, complete the cancel.

ENHANCEMENTS:

* If the deployment configuration includes a truthy SkipNotifications input, slack notifier will not ping slack.

## 0.0.7

BUG FIXES:

* If the production auto scaling group is temporarily above its max instance count, clamp instance count for preventing scale in to the configured max instance count.

## 0.0.6

BUG FIXES:

* Don't have syntax errors.

## 0.0.5

ENHANCEMENTS:

* Support AWS Provider 4.x.

## 0.0.4

BUG FIXES:

* If the production auto scaling group is temporarily above its max instance count, clamp instance count for the new auto scaling group to the configured max instance count.

## 0.0.3

ENHANCEMENTS:

* Support "rollback" of an intial deployment. This will reset to as clean a state as possible.

KNOWN ISSUES:

* If deployment of a web service encounters an error when cloning the template autoscaling group the cloned target groups will not be deleted by the rollback.

## 0.0.2

ENHANCEMENTS:

* Make deployer role name configurable.
* Allow zero sized auto scaling groups.

## 0.0.1

Initial release
