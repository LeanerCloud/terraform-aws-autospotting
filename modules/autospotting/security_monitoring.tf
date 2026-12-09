# ──── Security Monitoring (conditional on enable_security_monitoring) ────

resource "aws_cloudwatch_log_metric_filter" "failed_login" {
  count          = var.enable_security_monitoring ? 1 : 0
  name           = "${module.label.id}-failed-login"
  log_group_name = aws_cloudwatch_log_group.lambda.name
  pattern        = "\"[AUDIT] Login FAILED\""

  metric_transformation {
    name      = "FailedLoginAttempts"
    namespace = "${module.label.id}/Security"
    value     = "1"
    unit      = "Count"
  }
}

resource "aws_cloudwatch_metric_alarm" "failed_login" {
  count               = var.enable_security_monitoring ? 1 : 0
  alarm_name          = "${module.label.id}-excessive-failed-logins"
  alarm_description   = "Alerts when there are more than 10 failed login attempts in 5 minutes (potential brute force attack)"
  metric_name         = "FailedLoginAttempts"
  namespace           = "${module.label.id}/Security"
  statistic           = "Sum"
  period              = 300
  evaluation_periods  = 1
  threshold           = 10
  comparison_operator = "GreaterThanThreshold"
  treat_missing_data  = "notBreaching"
  alarm_actions       = [aws_sns_topic.email_notification.arn]

  tags = module.label.tags
}

resource "aws_cloudwatch_log_metric_filter" "unauthorized_access" {
  count          = var.enable_security_monitoring ? 1 : 0
  name           = "${module.label.id}-unauthorized-access"
  log_group_name = aws_cloudwatch_log_group.lambda.name
  pattern        = "?\"[SECURITY] IDOR attempt\" ?\"[AUDIT] Invalid API key attempt\""

  metric_transformation {
    name      = "UnauthorizedAccessAttempts"
    namespace = "${module.label.id}/Security"
    value     = "1"
    unit      = "Count"
  }
}

resource "aws_cloudwatch_metric_alarm" "unauthorized_access" {
  count               = var.enable_security_monitoring ? 1 : 0
  alarm_name          = "${module.label.id}-unauthorized-access"
  alarm_description   = "Alerts when there are repeated cross-user access (IDOR) attempts or rejected API keys"
  metric_name         = "UnauthorizedAccessAttempts"
  namespace           = "${module.label.id}/Security"
  statistic           = "Sum"
  period              = 300
  evaluation_periods  = 1
  threshold           = 5
  comparison_operator = "GreaterThanThreshold"
  treat_missing_data  = "notBreaching"
  alarm_actions       = [aws_sns_topic.email_notification.arn]

  tags = module.label.tags
}

resource "aws_cloudwatch_log_metric_filter" "rate_limit" {
  count          = var.enable_security_monitoring ? 1 : 0
  name           = "${module.label.id}-rate-limit"
  log_group_name = aws_cloudwatch_log_group.lambda.name
  pattern        = "\"[SECURITY] RateLimited\""

  metric_transformation {
    name      = "RateLimitedRequests"
    namespace = "${module.label.id}/Security"
    value     = "1"
    unit      = "Count"
  }
}

resource "aws_cloudwatch_metric_alarm" "rate_limit" {
  count               = var.enable_security_monitoring ? 1 : 0
  alarm_name          = "${module.label.id}-excessive-rate-limiting"
  alarm_description   = "Alerts when many requests are being rate limited (potential DoS attack)"
  metric_name         = "RateLimitedRequests"
  namespace           = "${module.label.id}/Security"
  statistic           = "Sum"
  period              = 300
  evaluation_periods  = 1
  threshold           = 50
  comparison_operator = "GreaterThanThreshold"
  treat_missing_data  = "notBreaching"
  alarm_actions       = [aws_sns_topic.email_notification.arn]

  tags = module.label.tags
}

resource "aws_cloudwatch_log_metric_filter" "admin_action" {
  count          = var.enable_cost_dashboard ? 1 : 0
  name           = "${module.label.id}-admin-action"
  log_group_name = aws_cloudwatch_log_group.lambda.name
  pattern        = "\"[AUDIT]\" \"admin=\""

  metric_transformation {
    name      = "AdminActions"
    namespace = "${module.label.id}/Security"
    value     = "1"
    unit      = "Count"
  }
}

resource "aws_cloudwatch_log_metric_filter" "cors_block" {
  count          = var.enable_security_monitoring ? 1 : 0
  name           = "${module.label.id}-cors-block"
  log_group_name = aws_cloudwatch_log_group.lambda.name
  pattern        = "\"[SECURITY] CORS\""

  metric_transformation {
    name      = "CORSBlockedRequests"
    namespace = "${module.label.id}/Security"
    value     = "1"
    unit      = "Count"
  }
}

resource "aws_cloudwatch_metric_alarm" "cors_block" {
  count               = var.enable_security_monitoring ? 1 : 0
  alarm_name          = "${module.label.id}-cors-blocked"
  alarm_description   = "Alerts when CORS is blocking requests (misconfiguration or attack)"
  metric_name         = "CORSBlockedRequests"
  namespace           = "${module.label.id}/Security"
  statistic           = "Sum"
  period              = 300
  evaluation_periods  = 1
  threshold           = 10
  comparison_operator = "GreaterThanThreshold"
  treat_missing_data  = "notBreaching"
  alarm_actions       = [aws_sns_topic.email_notification.arn]

  tags = module.label.tags
}

resource "aws_cloudwatch_log_metric_filter" "dropped_event" {
  count          = var.enable_security_monitoring ? 1 : 0
  name           = "${module.label.id}-dropped-event"
  log_group_name = aws_cloudwatch_log_group.lambda.name
  pattern        = "\"ERROR: event dropped, not retried\""

  metric_transformation {
    name      = "DroppedEvents"
    namespace = "${module.label.id}/Events"
    value     = "1"
    unit      = "Count"
  }
}

resource "aws_cloudwatch_metric_alarm" "dropped_event" {
  count               = var.enable_security_monitoring ? 1 : 0
  alarm_name          = "${module.label.id}-dropped-event"
  alarm_description   = "Warns that an event failed and was dropped without a retry"
  metric_name         = "DroppedEvents"
  namespace           = "${module.label.id}/Events"
  statistic           = "Sum"
  period              = 300
  evaluation_periods  = 1
  threshold           = 0
  comparison_operator = "GreaterThanThreshold"
  treat_missing_data  = "notBreaching"
  alarm_actions       = [aws_sns_topic.email_notification.arn]

  tags = module.label.tags
}

resource "aws_cloudwatch_log_metric_filter" "recovered_panic" {
  count          = var.enable_security_monitoring ? 1 : 0
  name           = "${module.label.id}-recovered-panic"
  log_group_name = aws_cloudwatch_log_group.lambda.name
  pattern        = "\"[ALARM] Recovered panic\""

  metric_transformation {
    name      = "RecoveredPanics"
    namespace = "${module.label.id}/Reliability"
    value     = "1"
    unit      = "Count"
  }
}

resource "aws_cloudwatch_metric_alarm" "recovered_panic" {
  count               = var.enable_security_monitoring ? 1 : 0
  alarm_name          = "${module.label.id}-recovered-worker-panic"
  alarm_description   = "Alerts when a per-item worker goroutine panic is recovered, which drops that item's results"
  metric_name         = "RecoveredPanics"
  namespace           = "${module.label.id}/Reliability"
  statistic           = "Sum"
  period              = 300
  evaluation_periods  = 1
  threshold           = 0
  comparison_operator = "GreaterThanThreshold"
  treat_missing_data  = "notBreaching"
  alarm_actions       = [aws_sns_topic.email_notification.arn]

  tags = module.label.tags
}

# ──── Billing & Invoicing Alarms (conditional on premium_features / saas_mode) ────

locals {
  billing_alarms = merge(
    local.premium_features ? {
      billing_metering_failure = {
        pattern     = "\"[ALARM] BillingMeteringFailure\""
        metric_name = "BillingMeteringFailures"
        alarm_name  = "BillingMeteringFailure"
        description = "Alerts when the billing/metering path fails, halting spot replacements until resolved"
        period      = 300
        threshold   = 0
      }
      metering_discounts_invalid = {
        pattern     = "\"[ALARM] MeteringDiscountsInvalid\""
        metric_name = "MeteringDiscountsInvalid"
        alarm_name  = "MeteringDiscountsInvalid"
        description = "Warns that the metering discount override is invalid and the built-in discount list is in force"
        period      = 300
        threshold   = 0
      }
      invoice_no_savings_data = {
        pattern     = "\"[ALARM] InvoiceNoSavingsData\""
        metric_name = "InvoiceNoSavingsData"
        alarm_name  = "InvoiceNoSavingsData"
        description = "Alerts when a company was not invoiced because it has no measured savings data for the month"
        period      = 300
        threshold   = 0
      }
      stripe_webhook_verification_failed = {
        pattern     = "\"[ALARM] StripeWebhookVerificationFailed\""
        metric_name = "StripeWebhookVerificationFailed"
        alarm_name  = "StripeWebhookVerificationFailed"
        description = "Alerts when Stripe webhook deliveries repeatedly fail verification"
        period      = 3600
        threshold   = 1
      }
      invoice_generation_failed = {
        pattern     = "\"[ALARM] InvoiceGenerationFailed\""
        metric_name = "InvoiceGenerationFailed"
        alarm_name  = "InvoiceGenerationFailed"
        description = "Alerts when the monthly invoice generation run failed and must be rerun"
        period      = 300
        threshold   = 0
      }
      invoice_send_ambiguous = {
        pattern     = "\"[ALARM] InvoiceSendAmbiguous\""
        metric_name = "InvoiceSendAmbiguous"
        alarm_name  = "InvoiceSendAmbiguous"
        description = "Alerts when an invoice email has an unknown delivery outcome and needs manual review"
        period      = 300
        threshold   = 0
      }
      invoice_low_savings_coverage = {
        pattern     = "\"[ALARM] InvoiceLowSavingsCoverage\""
        metric_name = "InvoiceLowSavingsCoverage"
        alarm_name  = "InvoiceLowSavingsCoverage"
        description = "Warns that a company was invoiced with measured savings hours below the coverage threshold"
        period      = 300
        threshold   = 0
      }
      savings_stamped_for_uninvoiced_company = {
        pattern     = "\"[ALARM] SavingsStampedForUninvoicedCompany\""
        metric_name = "SavingsStampedForUninvoicedCompany"
        alarm_name  = "SavingsStampedForUninvoicedCompany"
        description = "Warns that hourly savings are stamped with a company that is not invoiced"
        period      = 300
        threshold   = 0
      }
      invoice_slow_pass_fallback = {
        pattern     = "\"[ALARM] InvoiceSlowPassFallback\""
        metric_name = "InvoiceSlowPassFallback"
        alarm_name  = "InvoiceSlowPassFallback"
        description = "Warns that an invoice scaled legacy savings rows by the currently configured pass interval above 60 minutes"
        period      = 300
        threshold   = 0
      }
      savings_schema_fallback = {
        pattern     = "\"[ALARM] SavingsSchemaFallback\""
        metric_name = "SavingsSchemaFallback"
        alarm_name  = "SavingsSchemaFallback"
        description = "Warns that the Glue savings table lacks the pass_minutes column"
        period      = 300
        threshold   = 0
      }
      customer_savings_unpublished = {
        pattern     = "\"[ALARM] CustomerSavingsUnpublished\""
        metric_name = "CustomerSavingsUnpublished"
        alarm_name  = "CustomerSavingsUnpublished"
        description = "Customer account savings could not be handed to the metering task, so they are not metered"
        period      = 300
        threshold   = 0
      }
    } : {},
    local.enable_saas_mode ? {
      billing_grace_sweep = {
        pattern     = "\"[ALARM] BillingGraceSweep\""
        metric_name = "BillingGraceSweep"
        alarm_name  = "BillingGraceSweep"
        description = "Alerts when the daily billing sweep failed and lapsed users accounts may still be processing"
        period      = 300
        threshold   = 0
      }
    } : {}
  )

  fargate_billing_filters = var.deploy_fargate ? {
    billing_metering_failure = {
      pattern     = "\"[ALARM] BillingMeteringFailure\""
      metric_name = "BillingMeteringFailures"
    }
    metering_discounts_invalid = {
      pattern     = "\"[ALARM] MeteringDiscountsInvalid\""
      metric_name = "MeteringDiscountsInvalid"
    }
  } : {}
}

resource "aws_cloudwatch_log_metric_filter" "billing" {
  for_each       = local.billing_alarms
  name           = "${module.label.id}-${each.key}"
  log_group_name = aws_cloudwatch_log_group.lambda.name
  pattern        = each.value.pattern

  metric_transformation {
    name      = each.value.metric_name
    namespace = "${module.label.id}/Billing"
    value     = "1"
    unit      = "Count"
  }
}

resource "aws_cloudwatch_log_metric_filter" "fargate_billing" {
  for_each       = local.fargate_billing_filters
  name           = "${module.label.id}-fargate-${each.key}"
  log_group_name = aws_cloudwatch_log_group.autospotting[0].name
  pattern        = each.value.pattern

  metric_transformation {
    name      = each.value.metric_name
    namespace = "${module.label.id}/Billing"
    value     = "1"
    unit      = "Count"
  }
}

resource "aws_cloudwatch_metric_alarm" "billing" {
  for_each            = local.billing_alarms
  alarm_name          = "${module.label.id}-${each.value.alarm_name}"
  alarm_description   = each.value.description
  metric_name         = each.value.metric_name
  namespace           = "${module.label.id}/Billing"
  statistic           = "Sum"
  period              = each.value.period
  evaluation_periods  = 1
  threshold           = each.value.threshold
  comparison_operator = "GreaterThanThreshold"
  treat_missing_data  = "notBreaching"
  alarm_actions       = [aws_sns_topic.email_notification.arn]

  tags = module.label.tags
}
