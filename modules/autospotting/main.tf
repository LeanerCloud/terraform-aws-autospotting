module "label" {
  source  = "git::https://github.com/cloudposse/terraform-null-label.git?ref=0.25.0"
  context = var.label_context
}

data "aws_caller_identity" "current" {}
data "aws_partition" "current" {}

locals {
  ecr_account_id = split(".", var.lambda_source_ecr)[0]
  # Premium features are available when using Marketplace (709825985650) or self-hosted ECRs
  premium_features = contains(["709825985650", "982534352845", "909626172446"], local.ecr_account_id)
  enable_saas_mode = local.premium_features && var.saas_mode
  has_any_customer_accounts = (
    local.premium_features && (
      var.allowed_customer_accounts != "" ||
      var.allowed_organizations != "" ||
      var.allow_unrestricted_events
    )
  )
  event_bus_open_to_any_account = (
    local.premium_features && (
      var.allow_unrestricted_events ||
      trimspace(var.allowed_customer_accounts) == "*"
    )
  )
  lambda_role_arn = var.use_existing_iam_role ? data.aws_arn.role_arn[0].arn : aws_iam_role.autospotting_role[0].arn
}

data "aws_arn" "role_arn" {
  count = var.use_existing_iam_role ? 1 : 0
  arn   = var.existing_iam_role_arn
}

data "aws_arn" "lambda_function_arn" {
  arn = aws_lambda_function.autospotting.arn
}

resource "aws_lambda_function" "autospotting" {
  function_name                  = "autospotting-lambda-${module.label.id}"
  package_type                   = "Image"
  architectures                  = [var.lambda_cpu_architecture]
  image_uri                      = "${aws_ecr_repository.autospotting.repository_url}:${var.lambda_source_image_tag}"
  role                           = local.lambda_role_arn
  timeout                        = var.lambda_timeout
  memory_size                    = var.lambda_memory_size
  reserved_concurrent_executions = var.lambda_reserved_concurrent_executions
  tags                           = merge(var.lambda_tags, module.label.tags)

  dynamic "tracing_config" {
    for_each = var.lambda_enable_xray ? [1] : []
    content {
      mode = "Active"
    }
  }

  environment {
    variables = merge(
      {
        # Core configuration
        ALLOWED_INSTANCE_TYPES                   = var.autospotting_allowed_instance_types
        AUTOMATED_INSTANCE_DATA_UPDATE           = var.autospotting_automated_instance_data_update
        INSTANCE_DATA_UPDATE_KEY                 = var.instance_data_update_key
        INSTANCE_DATA_UPDATE_KEY_SECRET_ARN      = var.instance_data_update_key_secret_arn
        AUTOSPOTTING_DEBUG                       = tostring(var.debug_logging)
        BIDDING_POLICY                           = var.autospotting_bidding_policy
        CENTRAL_CONFIG_BUCKET_OWNER              = var.central_config_bucket_owner
        CONSIDER_EBS_BANDWIDTH                   = var.autospotting_consider_ebs_bandwidth
        CORS_ALLOWED_ORIGINS                     = var.cors_allowed_origins
        CRON_SCHEDULE                            = var.autospotting_cron_schedule
        CRON_SCHEDULE_STATE                      = var.autospotting_cron_schedule_state
        CRON_TIMEZONE                            = var.autospotting_cron_timezone
        DISALLOWED_INSTANCE_TYPES                = var.autospotting_disallowed_instance_types
        ENABLE_INSTANCE_REBALANCE_RECOMMENDATION = var.autospotting_enable_instance_rebalance_recommendation
        EXECUTION_FREQUENCY                      = var.lambda_run_frequency
        HANDLE_LIFECYCLE_HOOK_EVENTS             = var.autospotting_handle_lifecycle_hook_events
        INSTANCE_TYPES_PER_AZ                    = var.autospotting_instance_types_per_az
        MIN_ON_DEMAND_NUMBER                     = var.autospotting_min_on_demand_number
        MIN_ON_DEMAND_PERCENTAGE                 = var.autospotting_min_on_demand_percentage
        NOTIFICATION_SNS_TOPIC                   = aws_sns_topic.email_notification.arn
        ON_DEMAND_PRICE_MULTIPLIER               = var.autospotting_on_demand_price_multiplier
        PRIORITIZED_INSTANCE_TYPES_BIAS          = var.autospotting_prioritized_instance_types_bias
        PRIVILEGED_OPS_QUEUE_URL                 = var.queue_privileged_operations ? aws_sqs_queue.autospotting_queue.id : ""
        REGIONS                                  = join(",", var.autospotting_regions_enabled)
        SAVINGS_REPORTS_FREQUENCY                = var.autospotting_savings_reports_frequency
        SPOT_ALLOCATION_STRATEGY                 = var.autospotting_spot_allocation_strategy
        SPOT_PRICE_BUFFER_PERCENTAGE             = var.autospotting_spot_price_buffer_percentage
        SQS_QUEUE_URL                            = aws_sqs_queue.autospotting_queue.id
        TAG_FILTERING_MODE                       = var.autospotting_tag_filtering_mode
        TAG_FILTERS                              = var.autospotting_tag_filters
        TRUSTED_PROXY_CIDRS                      = var.trusted_proxy_cidrs

        # Multi-account
        ALLOWED_CUSTOMER_ACCOUNTS    = var.allowed_customer_accounts
        CUSTOMER_EXECUTION_ROLE_NAME = var.customer_execution_role_name
        CUSTOMER_TEMPLATE_URL        = var.customer_template_url
        LAMBDA_ROLE_ARN              = local.lambda_role_arn
        PRE_APPROVED_COMPANIES       = var.pre_approved_companies
        MAIN_ACCOUNT_ID              = data.aws_caller_identity.current.account_id
        REQUIRE_ACCOUNT_ENROLLMENT   = var.require_account_enrollment
        SAAS_MODE                    = var.saas_mode
        INVOICE_MODE                 = var.invoice_mode
        METERING_TASK_DEPLOYED       = tostring(var.deploy_fargate)
        ENABLE_COST_API              = tostring(var.enable_cost_dashboard)

        # Core tables (always created, matching CFN)
        CUSTOMER_ACCOUNTS_TABLE = aws_dynamodb_table.customer_accounts.name
        COMPANIES_TABLE         = aws_dynamodb_table.companies.name
        BLOCKED_ACCOUNTS_TABLE  = aws_dynamodb_table.blocked_accounts.name
        RATE_LIMIT_TABLE        = aws_dynamodb_table.rate_limit.name
        LOCKING_TABLE           = aws_dynamodb_table.locking.name
        DEFERRED_ACTIONS_TABLE  = aws_dynamodb_table.deferred_actions.name

        # RISP Coverage
        ENABLE_RISP_COVERAGE          = var.enable_risp_coverage
        RISP_BILLING_ACCOUNT_ROLE_ARN = var.risp_billing_account_role_arn
        RISP_COVERAGE_THRESHOLD       = var.risp_coverage_threshold
      },

      # Cost dashboard references (conditional)
      var.enable_cost_dashboard ? {
        DASHBOARD_API_KEY_SECRET_ARN      = aws_secretsmanager_secret.dashboard_api_key[0].arn
        TOKEN_HASHING_SECRET_ARN          = aws_secretsmanager_secret.token_hashing[0].arn
        COST_DYNAMODB_TABLE               = aws_dynamodb_table.cost_snapshots[0].name
        COST_HISTORY_BUCKET               = aws_s3_bucket.cost_history[0].id
        ATHENA_DATABASE                   = aws_glue_catalog_database.cost_data[0].name
        ATHENA_WORKGROUP                  = aws_athena_workgroup.cost_analytics[0].name
        GLOBAL_CONFIG_TABLE               = aws_dynamodb_table.global_config[0].name
        USERS_TABLE                       = aws_dynamodb_table.users[0].name
        COMPANY_MEMBERSHIPS_TABLE         = aws_dynamodb_table.company_memberships[0].name
        INVITATIONS_TABLE                 = aws_dynamodb_table.invitations[0].name
        INVOICES_TABLE                    = aws_dynamodb_table.invoices[0].name
        COMPANY_SETTINGS_TABLE            = aws_dynamodb_table.company_settings[0].name
        ACCOUNT_SETTINGS_TABLE            = aws_dynamodb_table.account_settings[0].name
        SES_FROM_ADDRESS                  = var.ses_from_address
        SES_CONFIGURATION_SET             = aws_ses_configuration_set.transactional[0].name
        ADMIN_EMAIL                       = var.admin_email
        STRIPE_API_KEY_SECRET_ARN         = aws_secretsmanager_secret.stripe_api_key[0].arn
        STRIPE_PUBLISHABLE_KEY_SECRET_ARN = aws_secretsmanager_secret.stripe_publishable_key[0].arn
        STRIPE_WEBHOOK_SECRET_ARN         = aws_secretsmanager_secret.stripe_webhook_secret[0].arn
        STRIPE_PRICE_ID_SECRET_ARN        = aws_secretsmanager_secret.stripe_price_id[0].arn
        DASHBOARD_URL                     = var.dashboard_domain_name != "" ? "https://${var.dashboard_domain_name}" : ""
      } : {},

      # RISP coverage table reference (conditional)
      var.enable_risp_coverage ? {
        RISP_COVERAGE_TABLE = aws_dynamodb_table.risp_coverage[0].name
      } : {},
    )
  }
  depends_on = [
    docker_registry_image.destination,
  ]
}

data "aws_iam_policy_document" "lambda_policy" {
  statement {
    actions = ["sts:AssumeRole"]
    principals {
      type = "Service"
      identifiers = [
        "lambda.amazonaws.com",
      ]
    }
  }
}

resource "aws_iam_role" "autospotting_role" {
  count                 = var.use_existing_iam_role ? 0 : 1
  name                  = var.lambda_execution_role_name != "" ? var.lambda_execution_role_name : "autospotting-role-${module.label.id}"
  path                  = "/lambda/"
  assume_role_policy    = data.aws_iam_policy_document.lambda_policy.json
  force_detach_policies = true
  permissions_boundary  = var.permissions_boundary_arn != "" ? var.permissions_boundary_arn : null
}

data "aws_iam_policy_document" "autospotting_policy" {
  count = var.use_existing_iam_role ? 0 : 1

  # AutoScaling read — Describe* does not support resource-level permissions
  statement {
    sid = "AutoScalingReadPermissions"
    actions = [
      "autoscaling:DescribeAutoScalingGroups",
      "autoscaling:DescribeInstanceRefreshes",
      "autoscaling:DescribeLaunchConfigurations",
      "autoscaling:DescribeLifecycleHooks",
      "autoscaling:DescribeTags",
    ]
    resources = ["*"]
  }

  # AutoScaling write — unconditioned because TagFilteringMode/TagFilters choose ASGs dynamically at runtime
  statement {
    sid = "AutoScalingWritePermissions"
    actions = [
      "autoscaling:AttachInstances",
      "autoscaling:CompleteLifecycleAction",
      "autoscaling:CreateOrUpdateTags",
      "autoscaling:DeleteTags",
      "autoscaling:ResumeProcesses",
      "autoscaling:SetInstanceProtection",
      "autoscaling:SuspendProcesses",
      "autoscaling:TerminateInstanceInAutoScalingGroup",
      "autoscaling:UpdateAutoScalingGroup",
    ]
    resources = ["*"]
  }

  # AWS Marketplace metering — does not support resource-level permissions
  statement {
    sid = "MarketplaceMetering"
    actions = [
      "aws-marketplace:MeterUsage",
      "aws-marketplace:RegisterUsage",
    ]
    resources = ["*"]
  }

  # CloudFormation — scoped to account stacks
  statement {
    sid = "CloudFormationRead"
    actions = [
      "cloudformation:Describe*",
      "cloudformation:DescribeStacks",
    ]
    resources = ["arn:${data.aws_partition.current.partition}:cloudformation:*:${data.aws_caller_identity.current.account_id}:stack/*"]
  }

  # CodeDeploy — dynamically discovered, cannot be pre-scoped
  statement {
    sid = "CodeDeployPermissions"
    actions = [
      "codedeploy:CreateDeployment",
      "codedeploy:GetApplicationRevision",
      "codedeploy:GetDeploymentConfig",
      "codedeploy:GetDeploymentGroup",
      "codedeploy:ListApplications",
      "codedeploy:ListDeploymentGroups",
    ]
    resources = ["*"]
  }

  # EC2 read — Describe* does not support resource-level permissions
  statement {
    sid = "EC2ReadPermissions"
    actions = [
      "ec2:DescribeAddresses",
      "ec2:DescribeImages",
      "ec2:DescribeInstanceAttribute",
      "ec2:DescribeInstances",
      "ec2:DescribeLaunchTemplates",
      "ec2:DescribeLaunchTemplateVersions",
      "ec2:DescribeRegions",
      "ec2:DescribeSecurityGroups",
      "ec2:DescribeSpotPriceHistory",
      "ec2:DescribeVolumes",
    ]
    resources = ["*"]
  }

  # EC2 write — security enforced via ASG tag conditions above
  statement {
    sid = "EC2WritePermissions"
    actions = [
      "ec2:AssociateAddress",
      "ec2:AttachVolume",
      "ec2:CreateFleet",
      "ec2:CreateLaunchTemplate",
      "ec2:CreateLaunchTemplateVersion",
      "ec2:CreateTags",
      "ec2:DeleteLaunchTemplate",
      "ec2:DeleteLaunchTemplateVersions",
      "ec2:DeleteTags",
      "ec2:DetachVolume",
      "ec2:DisassociateAddress",
      "ec2:RunInstances",
      "ec2:TerminateInstances",
    ]
    resources = ["*"]
  }

  # Elastic Beanstalk — Describe* does not support resource-level permissions
  statement {
    sid       = "ElasticBeanstalkRead"
    actions   = ["elasticbeanstalk:DescribeEnvironments"]
    resources = ["*"]
  }

  # ECS — cluster discovery is dynamic across all enabled ASGs
  statement {
    sid = "ECSPermissions"
    actions = [
      "ecs:DescribeContainerInstances",
      "ecs:ListClusters",
      "ecs:ListContainerInstances",
      "ecs:UpdateContainerInstancesState",
    ]
    resources = ["*"]
  }

  # ELB — dynamically discovers load balancers attached to ASGs
  statement {
    sid = "ELBPermissions"
    actions = [
      "elasticloadbalancing:DeregisterInstancesFromLoadBalancer",
      "elasticloadbalancing:DeregisterTargets",
      "elasticloadbalancing:DescribeLoadBalancers",
      "elasticloadbalancing:DescribeTargetHealth",
      "elasticloadbalancing:RegisterInstancesWithLoadBalancer",
      "elasticloadbalancing:RegisterTargets",
    ]
    resources = ["*"]
  }

  # IAM — scoped to account service-linked roles
  statement {
    sid     = "IAMServiceLinkedRole"
    actions = ["iam:CreateServiceLinkedRole"]
    resources = [
      "arn:${data.aws_partition.current.partition}:iam::${data.aws_caller_identity.current.account_id}:role/aws-service-role/*",
    ]
  }

  # IAM PassRole — scoped to account roles, restricted to EC2 and AutoScaling services
  statement {
    sid     = "IAMPassRole"
    actions = ["iam:PassRole"]
    resources = [
      "arn:${data.aws_partition.current.partition}:iam::${data.aws_caller_identity.current.account_id}:role/*",
    ]
    condition {
      test     = "StringEquals"
      variable = "iam:PassedToService"
      values   = ["ec2.amazonaws.com", "autoscaling.amazonaws.com"]
    }
  }

  # CloudWatch Logs — scoped to autospotting Lambda log groups
  statement {
    sid = "CloudWatchLogs"
    actions = [
      "logs:CreateLogGroup",
      "logs:CreateLogStream",
      "logs:PutLogEvents",
    ]
    resources = [
      "arn:${data.aws_partition.current.partition}:logs:*:${data.aws_caller_identity.current.account_id}:log-group:/aws/lambda/autospotting-*",
      "arn:${data.aws_partition.current.partition}:logs:*:${data.aws_caller_identity.current.account_id}:log-group:/aws/lambda/autospotting-*:*",
    ]
  }

  # SNS — scoped to autospotting notification topics
  statement {
    sid     = "SNSPublish"
    actions = ["sns:Publish"]
    resources = [
      "arn:${data.aws_partition.current.partition}:sns:*:${data.aws_caller_identity.current.account_id}:*autospotting*",
    ]
  }

  # SQS — scoped to the standard events queue
  statement {
    sid = "SQSAccess"
    actions = [
      "sqs:ReceiveMessage",
      "sqs:SendMessage",
      "sqs:DeleteMessage",
      "sqs:GetQueueAttributes",
    ]
    resources = [aws_sqs_queue.autospotting_queue.arn]
  }

  statement {
    sid       = "SQSDeferredActionsFailureDestination"
    actions   = ["sqs:SendMessage"]
    resources = [aws_sqs_queue.deferred_actions_failure.arn]
  }

  statement {
    sid       = "SQSAsyncFailureDestination"
    actions   = ["sqs:SendMessage"]
    resources = [aws_sqs_queue.autospotting_dlq.arn]
  }

  # SSM — scoped to autospotting parameters
  statement {
    sid = "SSMParameters"
    actions = [
      "ssm:GetParameter",
      "ssm:PutParameter",
      "ssm:GetParameterHistory",
    ]
    resources = ["arn:${data.aws_partition.current.partition}:ssm:${data.aws_region.current.id}:${data.aws_caller_identity.current.account_id}:parameter/autospotting*"]
  }
}

resource "aws_iam_role_policy" "autospotting_policy_lambda" {
  count  = var.use_existing_iam_role ? 0 : 1
  name   = "policy_for_lambda_${module.label.id}"
  role   = aws_iam_role.autospotting_role[count.index].id
  policy = data.aws_iam_policy_document.autospotting_policy[count.index].json
}

# Allow Lambda self-invocation from other regions
resource "aws_lambda_permission" "invoke_from_other_regions" {
  action         = "lambda:InvokeFunction"
  function_name  = aws_lambda_function.autospotting.function_name
  principal      = "lambda.amazonaws.com"
  source_account = data.aws_caller_identity.current.account_id
}

# Service-linked roles
resource "aws_iam_service_linked_role" "spot" {
  count            = var.create_service_linked_roles ? 1 : 0
  aws_service_name = "spot.amazonaws.com"
}

resource "random_id" "suffix" {
  byte_length = 4
}

resource "aws_sqs_queue" "autospotting_queue" {
  name                       = var.sqs_queue_name != "" ? var.sqs_queue_name : "${module.label.id}-sqs"
  message_retention_seconds  = 7200
  visibility_timeout_seconds = 1080
  sqs_managed_sse_enabled    = true

  redrive_policy = jsonencode({
    deadLetterTargetArn = aws_sqs_queue.autospotting_dlq.arn
    maxReceiveCount     = 5
  })
}

resource "aws_sqs_queue" "autospotting_dlq" {
  name                      = "${module.label.id}-dlq"
  message_retention_seconds = 1209600
  sqs_managed_sse_enabled   = true
}

resource "aws_sqs_queue" "deferred_actions_failure" {
  name                      = "${module.label.id}-deferred-failures"
  message_retention_seconds = 1209600
  sqs_managed_sse_enabled   = true
}

# CustomerAccountRegistration — listen for CFN stack events from customer accounts
resource "aws_cloudwatch_event_rule" "customer_account_registration" {
  count       = local.has_any_customer_accounts ? 1 : 0
  name        = "${module.label.id}-CustomerAccountRegistration"
  description = "Listens for CloudFormation stack completion events from customer accounts to trigger account registration"

  event_pattern = jsonencode({
    "detail-type" = ["CloudFormation Stack Status Change"]
    source        = ["aws.cloudformation"]
    detail = {
      "status-details" = {
        status = ["CREATE_COMPLETE", "UPDATE_COMPLETE"]
      }
    }
  })
}

resource "aws_cloudwatch_event_target" "customer_account_registration" {
  count = local.has_any_customer_accounts ? 1 : 0
  rule  = aws_cloudwatch_event_rule.customer_account_registration[0].name
  arn   = aws_sqs_queue.autospotting_queue.arn
}

resource "aws_lambda_function_event_invoke_config" "autospotting" {
  function_name          = aws_lambda_function.autospotting.function_name
  qualifier              = "$LATEST"
  maximum_retry_attempts = 0

  destination_config {
    on_failure {
      destination = aws_sqs_queue.autospotting_dlq.arn
    }
  }

  depends_on = [aws_iam_role_policy.autospotting_policy_lambda]
}

resource "aws_lambda_event_source_mapping" "autospotting_lambda_event_source_mapping_new_role" {
  count            = var.use_existing_iam_role ? 0 : 1
  event_source_arn = aws_sqs_queue.autospotting_queue.arn
  function_name    = aws_lambda_function.autospotting.arn
  batch_size       = 1

  scaling_config {
    maximum_concurrency = 50
  }

  depends_on = [aws_iam_role_policy.autospotting_policy_lambda]
}

resource "aws_lambda_event_source_mapping" "autospotting_lambda_event_source_mapping_existing_role" {
  count            = var.use_existing_iam_role ? 1 : 0
  event_source_arn = aws_sqs_queue.autospotting_queue.arn
  batch_size       = 1
  function_name    = aws_lambda_function.autospotting.arn

  scaling_config {
    maximum_concurrency = 50
  }
}

# DeferredActions DynamoDB Streams event source mapping
# Processes TTL-expired items (REMOVE events from DynamoDB service) for deferred spot replacements
resource "aws_lambda_event_source_mapping" "deferred_actions_stream" {
  count                         = var.use_existing_iam_role ? 0 : 1
  event_source_arn              = aws_dynamodb_table.deferred_actions.stream_arn
  function_name                 = aws_lambda_function.autospotting.arn
  starting_position             = "LATEST"
  batch_size                    = 1
  maximum_retry_attempts        = 5
  maximum_record_age_in_seconds = 3600
  parallelization_factor        = 10

  destination_config {
    on_failure {
      destination_arn = aws_sqs_queue.deferred_actions_failure.arn
    }
  }

  filter_criteria {
    filter {
      pattern = jsonencode({
        eventName = ["REMOVE"]
        userIdentity = {
          type        = ["Service"]
          principalId = ["dynamodb.amazonaws.com"]
        }
      })
    }
  }

  depends_on = [aws_iam_role_policy.autospotting_policy_lambda]
}

resource "aws_lambda_event_source_mapping" "deferred_actions_stream_existing_role" {
  count                         = var.use_existing_iam_role ? 1 : 0
  event_source_arn              = aws_dynamodb_table.deferred_actions.stream_arn
  function_name                 = aws_lambda_function.autospotting.arn
  starting_position             = "LATEST"
  batch_size                    = 1
  maximum_retry_attempts        = 5
  maximum_record_age_in_seconds = 3600
  parallelization_factor        = 10

  destination_config {
    on_failure {
      destination_arn = aws_sqs_queue.deferred_actions_failure.arn
    }
  }

  filter_criteria {
    filter {
      pattern = jsonencode({
        eventName = ["REMOVE"]
        userIdentity = {
          type        = ["Service"]
          principalId = ["dynamodb.amazonaws.com"]
        }
      })
    }
  }
}

resource "aws_cloudwatch_log_group" "lambda" {
  name              = "/aws/lambda/autospotting-lambda-${module.label.id}"
  retention_in_days = var.log_retention_days
}

resource "aws_ssm_parameter" "metering_status_seed" {
  count = local.premium_features && !var.deploy_fargate ? 1 : 0
  name  = "autospotting-metering"
  type  = "String"
  value = "success"

  lifecycle {
    ignore_changes = [value]
  }
}

resource "aws_sns_topic" "email_notification" {
  name              = "email_notifications_${module.label.id}"
  kms_master_key_id = var.enable_kms_encryption ? aws_kms_key.sns[0].arn : null
}

resource "aws_sns_topic_subscription" "email_subscription" {
  for_each = toset(var.notify_email_addresses)

  topic_arn = aws_sns_topic.email_notification.arn
  protocol  = "email"
  endpoint  = each.value
}

