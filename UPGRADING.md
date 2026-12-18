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

  Tested plan with this block: `Plan: 1 to import, 53 to add, 14 to change,
  11 to destroy.` Do not use the `terraform import` CLI for this before the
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

## Test environment

The plan numbers above come from Terraform v1.10.5 with the AWS provider 6.x,
against a copy of a real 1.3.0-tf1 state with `deploy_fargate` on. The plan
numbers and the CLI import failure were observed on 1.10.5 only. Nothing was run
on Terraform 1.3 or 1.4.
