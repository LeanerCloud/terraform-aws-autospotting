# Upgrading from 1.3.x (`v1.3.0-tf1`) to 1.4.x

`moved.tf` renames `module.aws_lambda_function` to `module.autospotting` and
re-indexes the Fargate resources, so a plain `terraform plan` keeps the ECR
repository, SNS topic, Lambda function, IAM roles, DynamoDB tables and regional
rules in state instead of destroying and recreating them. Tested against a real
1.3.0-tf1 state: no "Provider configuration not present" errors.

## Things the plan still changes

- **SQS queue**: the old FIFO queue (`aws_sqs_queue.autospotting_fifo_queue`) has
  no equivalent. 1.4 uses a standard queue (`aws_sqs_queue.autospotting_queue`)
  plus DLQs; a queue cannot change type. The old queue, its queue policy and the
  Lambda event source mapping are replaced. Messages in flight on the old queue
  are lost (retention was 15 minutes).
- **Lambda log group**: Lambda creates `/aws/lambda/autospotting-lambda-<id>` on
  first invoke, so the new `aws_cloudwatch_log_group.lambda` would fail with
  `ResourceAlreadyExistsException`. Import it with an `import` block in your
  own root configuration (this needs Terraform >= 1.5 in the caller; the module
  itself only requires >= 1.3):

  ```hcl
  import {
    to = module.<name>.module.autospotting.aws_cloudwatch_log_group.lambda
    id = "/aws/lambda/autospotting-lambda-<id>"
  }
  ```

  Tested plan with this block on a copy of the state: `Plan: 1 to import, 53 to
  add, 14 to change, 11 to destroy.` (the live runs are in the next section). Do not use the `terraform import` CLI for this before the
  first apply: on Terraform 1.10.5 it failed with "Provider configuration
  not present" because the old `module.aws_lambda_function` addresses were still
  in state (the CLI did not apply the `moved` blocks). `terraform apply
  -refresh-only` is not a usable workaround: it evaluates the new configuration
  against the old state, where resources that only exist in 1.4 (such as
  `aws_iam_role.billing_task`) are not yet present, and it stopped with
  `Invalid index`. Callers on Terraform 1.3 or 1.4 have no tested path;
  using Terraform >= 1.5 for this step is the only verified route. The old, unused root group `/aws/lambda/<id>` is destroyed.
- **Fargate VPC**: the CIDR default changed from `10.0.0.0/24` to
  `192.168.0.0/24`, which replaces the VPC and subnets. Keep the VPC by setting
  `fargate_vpc_cidr = "10.0.0.0/24"`.
- **ECS task definition**: replaced (new task role and container settings).
- **Removed IAM objects** (destroyed, no replacement): `ecs_task_execution_policy`,
  `task_scheduler_role` and policy, `autospotting_policy_fargate`, and the two
  task-execution policy attachments.
- **In-place updates**: Lambda function (memory, timeout, concurrency, env vars),
  IAM roles/policies, EventBridge targets, internet gateway tags.
- **`deploy_fargate = false`**: expected from the `count` conditions, not run:
  the Fargate resources (ECS cluster, task definition, schedule, billing log
  group) would be destroyed because they are now conditional.
- **Queue policies**: the new `aws_sqs_queue_policy.autospotting_sqs[0]` is
  created, and the regional `autospotting_events_to_sqs[0]` is destroyed
  (it belongs to the old FIFO queue).

## Removed or renamed root variables and outputs

Setting a removed variable fails with "unsupported argument".

| v1.3.0-tf1 | 1.4.x |
|---|---|
| `autospotting_allow_parallel_instance_replacements` | removed |
| `autospotting_disable_instance_rebalance_recommendation` | removed (it was unused in 1.3.0-tf1); use `autospotting_enable_instance_rebalance_recommendation`, which already existed |

No outputs were removed.

Changed defaults that alter behaviour if you did not set them:
`lambda_cpu_architecture` `x86_64` to `arm64`, `lambda_memory_size` 512 to 1024,
`lambda_timeout` 300 to 900, `autospotting_instance_types_per_az` 1 to 2, and
`autospotting_prioritized_instance_types_bias` `prefer_newer_generations` to
`lower_cost`. `autospotting_termination_notification_action` keeps its default
`"auto"` but is deprecated and no longer passed to the Lambda, so it has no
effect. 40 new variables were added.

## Version requirements

The 1.3.0-tf1 `modules/lambda/versions.tf` only required Terraform >= 0.12.
1.4.x needs Terraform >= 1.3, AWS provider >= 5.0, random >= 3.0 and
kreuzwerker/docker ~> 3.0; `terraform init` fails with older versions.

## Live upgrade results

Two real 1.3.0-tf1 stacks were upgraded end to end on Terraform 1.10.5 with the
`moved.tf` blocks and the log-group `import {}` block. Plan:
`1 to import, 54 to add, 14 to change, 16 to destroy`. Apply: `1 imported, 54
added, 14 changed, 16 destroyed`. A second plan showed no changes, and the
Lambda ran correctly on arm64. Terraform 1.3 and 1.4 were not tested.

The plan counts above assume the image comes from a registry that is not one of
the publisher's own. When `lambda_source_ecr` points at one of the publisher
registries (the ones `premium_features` in `modules/autospotting/main.tf` accepts),
the module also creates 11 billing metric filters and 11 billing alarms, so
expect `1 to import, 76 to add, 14 to change, 16 to destroy`. A third live run
with such a source (`76 added`, 0 errors, second plan clean) confirmed this.

The counts depend on the image tag and the module source path. The 16 destroys
are 9 pure destroys plus 7 replacements: the ECS task definition, the Lambda
event source mapping, `docker_image`, `docker_tag`, `docker_registry_image` and
two `local_file` resources (the last five are replaced because the image tag or
source changed; this is expected). The ECR repository, SNS topic and Lambda
function are not destroyed or replaced, and the DynamoDB tables are created
fresh (they did not exist in 1.3).

Other settings the tests relied on:

- `create_service_linked_roles` defaults to `true` (it creates the Spot role,
  and the ECS role when Fargate is on). The old test state had none, so the
  tests set it to `false`. If your account already has these roles, set
  `create_service_linked_roles = false`, otherwise creation fails because they
  already exist.
- `lambda_source_image` is the image name inside the ECR repository given by
  `lambda_source_ecr` (the variable default is `cloudutil/autospotting`); a name
  that does not exist there fails the docker pull with a manifest-unknown error.

## Destroying the module

`modules/autospotting/dynamodb.tf` sets `lifecycle { prevent_destroy = true }`
on three tables: `customer_accounts` (line 86), `companies` (line 114) and
`invoices` (line 514). `terraform destroy` therefore fails with "Instance cannot
be destroyed" by design, and the live test stacks hit this. Either remove those
guards in your copy of the module, or take the tables out of state first
(this keeps the tables in AWS):

```
terraform state rm 'module.<name>.module.autospotting.aws_dynamodb_table.customer_accounts'
terraform state rm 'module.<name>.module.autospotting.aws_dynamodb_table.companies'
terraform state rm 'module.<name>.module.autospotting.aws_dynamodb_table.invoices'   # only if this table exists in your state
terraform destroy
```

The `invoices` table exists only in some configurations: `state rm` fails with
"No matching objects found" when it is not in your state, so run `terraform state
list | grep dynamodb_table` first and skip the commands for tables that are not
listed. The first two commands and the final `terraform destroy` were run for
real on a live test stack (109 resources destroyed, 0 errors).

I only checked the syntax on a scratch copy of the old state (`terraform plan
-destroy` planned 35 destroys; `state rm -dry-run` accepted the address form).
That state has no DynamoDB tables, so the guard error itself was not reproduced
there, and no destroy was run. `-target` before the first apply fails with
"Moved resource instances excluded by targeting", so use it only after the
upgrade apply.

## Test environment

The plan numbers above come from Terraform v1.10.5 with the AWS provider 6.x,
against a copy of a real 1.3.0-tf1 state with `deploy_fargate` on. The plan
numbers and the CLI import failure were observed on 1.10.5 only. Nothing was run
on Terraform 1.3 or 1.4.

# GovCloud support

The new `govcloud_regions` variable (default `["us-gov-west-1", "us-gov-east-1"]`)
replaces `autospotting_regions_enabled` when the module is applied in the
`aws-us-gov` partition; in the commercial partition nothing changes. The
per-region provider aliases and regional modules in `modules/regional` are
generated from `data.aws_regions`, which lists the GovCloud regions in that
partition, so in GovCloud run `terraform apply` twice: the first apply
regenerates `providers.tf` and `regional.tf`, the second creates the regional
resources (the same two-step flow as changing the regions in the commercial
partition). GovCloud is untested, and `lambda_source_ecr` must point at a
registry reachable from GovCloud (the default is the commercial Marketplace
registry).

The `regions` output is now a list in the order given instead of a sorted set
(cosmetic, nothing in the module uses it). The first GovCloud apply creates no
regional resources and reports no error until the second apply, so check that
the regional EventBridge rules exist. See the README GovCloud section for the
ECR token region, `lambda_use_public_ecr`, `premium_features` and `aws-cn`
limitations.
