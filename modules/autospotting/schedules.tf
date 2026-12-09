# ──── Scheduled Events ────

# Cost collection: hourly (conditional on enable_cost_dashboard)
resource "aws_cloudwatch_event_rule" "cost_collection" {
  count               = var.enable_cost_dashboard ? 1 : 0
  name                = "${module.label.id}-cost-collection"
  description         = "Hourly cost data collection"
  schedule_expression = "rate(1 hour)"

  tags = module.label.tags
}

resource "aws_cloudwatch_event_target" "cost_collection" {
  count     = var.enable_cost_dashboard ? 1 : 0
  rule      = aws_cloudwatch_event_rule.cost_collection[0].name
  target_id = "cost-collection"
  arn       = aws_sqs_queue.autospotting_queue.arn

  input = jsonencode({
    action = "collect_costs"
  })
}

# RISP coverage collection: weekly Sunday 6AM UTC (conditional on enable_risp_coverage)
resource "aws_cloudwatch_event_rule" "risp_collection" {
  count               = var.enable_risp_coverage ? 1 : 0
  name                = "${module.label.id}-risp-collection"
  description         = "Weekly RI/SP coverage data collection"
  schedule_expression = "cron(0 6 ? * SUN *)"

  tags = module.label.tags
}

resource "aws_cloudwatch_event_target" "risp_collection" {
  count     = var.enable_risp_coverage ? 1 : 0
  rule      = aws_cloudwatch_event_rule.risp_collection[0].name
  target_id = "risp-collection"
  arn       = aws_sqs_queue.autospotting_queue.arn

  input = jsonencode({
    action = "collect_risp_coverage"
  })
}

# Invoice generation: monthly 1st at 9AM UTC (conditional on enable_cost_dashboard)
resource "aws_cloudwatch_event_rule" "invoice_generation" {
  count               = var.enable_cost_dashboard ? 1 : 0
  name                = "${module.label.id}-invoice-generation"
  description         = "Monthly invoice generation"
  schedule_expression = "cron(0 9 1 * ? *)"

  tags = module.label.tags
}

resource "aws_cloudwatch_event_target" "invoice_generation" {
  count     = var.enable_cost_dashboard ? 1 : 0
  rule      = aws_cloudwatch_event_rule.invoice_generation[0].name
  target_id = "invoice-generation"
  arn       = aws_sqs_queue.autospotting_queue.arn

  input = jsonencode({
    action = "generate_invoices"
  })
}

# Trial expiration check: daily 6AM UTC (conditional on enable_saas_mode)
resource "aws_cloudwatch_event_rule" "trial_expiration" {
  count               = local.enable_saas_mode ? 1 : 0
  name                = "${module.label.id}-trial-expiration"
  description         = "Daily trial expiration check"
  schedule_expression = "cron(0 6 * * ? *)"

  tags = module.label.tags
}

resource "aws_cloudwatch_event_target" "trial_expiration" {
  count     = local.enable_saas_mode ? 1 : 0
  rule      = aws_cloudwatch_event_rule.trial_expiration[0].name
  target_id = "trial-expiration"
  arn       = aws_sqs_queue.autospotting_queue.arn

  input = jsonencode({
    action = "check_expired_trials"
  })
}
