# ──── CloudWatch Alarms ────

# Lambda alarms are conditional on enable_security_monitoring (matches CFN DeploySecurityMonitoring)
resource "aws_cloudwatch_metric_alarm" "lambda_errors" {
  count               = var.enable_security_monitoring ? 1 : 0
  alarm_name          = "${module.label.id}-lambda-errors"
  comparison_operator = "GreaterThanThreshold"
  evaluation_periods  = 1
  metric_name         = "Errors"
  namespace           = "AWS/Lambda"
  period              = 300
  statistic           = "Sum"
  threshold           = 5
  treat_missing_data  = "notBreaching"
  alarm_description   = "Lambda function error rate exceeded threshold"
  alarm_actions       = [aws_sns_topic.email_notification.arn]

  dimensions = {
    FunctionName = aws_lambda_function.autospotting.function_name
  }

  tags = module.label.tags
}

resource "aws_cloudwatch_metric_alarm" "lambda_throttles" {
  count               = var.enable_security_monitoring ? 1 : 0
  alarm_name          = "${module.label.id}-lambda-throttles"
  comparison_operator = "GreaterThanThreshold"
  evaluation_periods  = 1
  metric_name         = "Throttles"
  namespace           = "AWS/Lambda"
  period              = 300
  statistic           = "Sum"
  threshold           = 1
  treat_missing_data  = "notBreaching"
  alarm_description   = "Lambda function is being throttled"
  alarm_actions       = [aws_sns_topic.email_notification.arn]

  dimensions = {
    FunctionName = aws_lambda_function.autospotting.function_name
  }

  tags = module.label.tags
}

resource "aws_cloudwatch_metric_alarm" "lambda_duration" {
  count               = var.enable_security_monitoring ? 1 : 0
  alarm_name          = "${module.label.id}-lambda-duration"
  comparison_operator = "GreaterThanThreshold"
  evaluation_periods  = 1
  metric_name         = "Duration"
  namespace           = "AWS/Lambda"
  period              = 300
  statistic           = "Maximum"
  # Intentional divergence from CFN: dynamically compute 90% of configured timeout
  threshold          = var.lambda_timeout * 1000 * 0.9
  treat_missing_data = "notBreaching"
  alarm_description  = "Lambda function duration approaching timeout"
  alarm_actions      = [aws_sns_topic.email_notification.arn]

  dimensions = {
    FunctionName = aws_lambda_function.autospotting.function_name
  }

  tags = module.label.tags
}

# SQS and DynamoDB alarms are unconditional (matches CFN)
resource "aws_cloudwatch_metric_alarm" "sqs_queue_depth" {
  alarm_name          = "${module.label.id}-sqs-queue-depth"
  comparison_operator = "GreaterThanThreshold"
  evaluation_periods  = 2
  metric_name         = "ApproximateNumberOfMessagesVisible"
  namespace           = "AWS/SQS"
  period              = 300
  statistic           = "Average"
  threshold           = 100
  alarm_description   = "SQS queue depth exceeded threshold"
  alarm_actions       = [aws_sns_topic.email_notification.arn]

  dimensions = {
    QueueName = aws_sqs_queue.autospotting_queue.name
  }

  tags = module.label.tags
}

resource "aws_cloudwatch_metric_alarm" "sqs_oldest_message_age" {
  alarm_name          = "${module.label.id}-sqs-oldest-message-age"
  comparison_operator = "GreaterThanThreshold"
  evaluation_periods  = 1
  metric_name         = "ApproximateAgeOfOldestMessage"
  namespace           = "AWS/SQS"
  period              = 300
  statistic           = "Maximum"
  threshold           = 3600
  treat_missing_data  = "notBreaching"
  alarm_description   = "Alerts when queued events approach the retention period and would be dropped"
  alarm_actions       = [aws_sns_topic.email_notification.arn]

  dimensions = {
    QueueName = aws_sqs_queue.autospotting_queue.name
  }

  tags = module.label.tags
}

resource "aws_cloudwatch_metric_alarm" "deferred_actions_failure" {
  alarm_name          = "${module.label.id}-deferred-actions-failures"
  comparison_operator = "GreaterThanOrEqualToThreshold"
  evaluation_periods  = 1
  metric_name         = "ApproximateNumberOfMessagesVisible"
  namespace           = "AWS/SQS"
  period              = 300
  statistic           = "Maximum"
  threshold           = 1
  treat_missing_data  = "notBreaching"
  alarm_description   = "A deferred-action stream record failed after its retries and was routed to the failure queue"
  alarm_actions       = [aws_sns_topic.email_notification.arn]

  dimensions = {
    QueueName = aws_sqs_queue.deferred_actions_failure.name
  }

  tags = module.label.tags
}

resource "aws_cloudwatch_metric_alarm" "sqs_dlq_messages" {
  alarm_name          = "${module.label.id}-sqs-dlq-messages"
  comparison_operator = "GreaterThanThreshold"
  evaluation_periods  = 1
  metric_name         = "ApproximateNumberOfMessagesVisible"
  namespace           = "AWS/SQS"
  period              = 300
  statistic           = "Sum"
  threshold           = 1
  alarm_description   = "Messages in dead letter queue indicate processing failures"
  alarm_actions       = [aws_sns_topic.email_notification.arn]

  dimensions = {
    QueueName = aws_sqs_queue.autospotting_dlq.name
  }

  tags = module.label.tags
}

resource "aws_cloudwatch_metric_alarm" "dynamodb_throttle" {
  alarm_name          = "${module.label.id}-dynamodb-throttles"
  alarm_description   = "Alerts when requests to the customer accounts, locking or rate limit tables are being throttled"
  evaluation_periods  = 1
  threshold           = 10
  comparison_operator = "GreaterThanThreshold"
  treat_missing_data  = "notBreaching"
  alarm_actions       = [aws_sns_topic.email_notification.arn]

  metric_query {
    id          = "throttled"
    label       = "Throttled requests"
    expression  = "SUM(METRICS())"
    return_data = true
  }

  metric_query {
    id          = "customers_read"
    return_data = false
    metric {
      namespace   = "AWS/DynamoDB"
      metric_name = "ReadThrottleEvents"
      period      = 300
      stat        = "Sum"
      dimensions = {
        TableName = aws_dynamodb_table.customer_accounts.name
      }
    }
  }

  metric_query {
    id          = "customers_write"
    return_data = false
    metric {
      namespace   = "AWS/DynamoDB"
      metric_name = "WriteThrottleEvents"
      period      = 300
      stat        = "Sum"
      dimensions = {
        TableName = aws_dynamodb_table.customer_accounts.name
      }
    }
  }

  metric_query {
    id          = "locks_read"
    return_data = false
    metric {
      namespace   = "AWS/DynamoDB"
      metric_name = "ReadThrottleEvents"
      period      = 300
      stat        = "Sum"
      dimensions = {
        TableName = aws_dynamodb_table.locking.name
      }
    }
  }

  metric_query {
    id          = "locks_write"
    return_data = false
    metric {
      namespace   = "AWS/DynamoDB"
      metric_name = "WriteThrottleEvents"
      period      = 300
      stat        = "Sum"
      dimensions = {
        TableName = aws_dynamodb_table.locking.name
      }
    }
  }

  metric_query {
    id          = "ratelimit_read"
    return_data = false
    metric {
      namespace   = "AWS/DynamoDB"
      metric_name = "ReadThrottleEvents"
      period      = 300
      stat        = "Sum"
      dimensions = {
        TableName = aws_dynamodb_table.rate_limit.name
      }
    }
  }

  metric_query {
    id          = "ratelimit_write"
    return_data = false
    metric {
      namespace   = "AWS/DynamoDB"
      metric_name = "WriteThrottleEvents"
      period      = 300
      stat        = "Sum"
      dimensions = {
        TableName = aws_dynamodb_table.rate_limit.name
      }
    }
  }

  tags = module.label.tags
}

resource "aws_cloudwatch_metric_alarm" "cost_dashboard_5xx" {
  count               = var.enable_cost_dashboard ? 1 : 0
  alarm_name          = "${module.label.id}-cost-dashboard-5xx-error-rate"
  alarm_description   = "Alerts when the cost-dashboard CloudFront distribution returns an elevated 5xx error rate"
  metric_name         = "5xxErrorRate"
  namespace           = "AWS/CloudFront"
  statistic           = "Average"
  period              = 300
  evaluation_periods  = 2
  threshold           = 5
  comparison_operator = "GreaterThanThreshold"
  treat_missing_data  = "notBreaching"
  alarm_actions       = [aws_sns_topic.email_notification.arn]

  dimensions = {
    DistributionId = aws_cloudfront_distribution.dashboard[0].id
    Region         = "Global"
  }

  tags = module.label.tags
}

resource "aws_cloudwatch_metric_alarm" "unrestricted_events_invocation_spike" {
  count               = local.event_bus_open_to_any_account ? 1 : 0
  alarm_name          = "${module.label.id}-unrestricted-events-invocation-spike"
  alarm_description   = "Alerts on a sustained spike in Lambda invocations while the default event bus accepts events from any AWS account"
  metric_name         = "Invocations"
  namespace           = "AWS/Lambda"
  statistic           = "Sum"
  period              = 300
  evaluation_periods  = 2
  threshold           = 1000
  comparison_operator = "GreaterThanThreshold"
  treat_missing_data  = "notBreaching"
  alarm_actions       = [aws_sns_topic.email_notification.arn]

  dimensions = {
    FunctionName = aws_lambda_function.autospotting.function_name
  }

  tags = module.label.tags
}
