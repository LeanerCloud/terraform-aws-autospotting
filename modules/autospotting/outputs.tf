output "function_name" {
  value = aws_lambda_function.autospotting.function_name
}

output "arn" {
  value = aws_lambda_function.autospotting.arn
}


output "sqs_queue_arn" {
  value = aws_sqs_queue.autospotting_queue.arn
}

output "sqs_queue_url" {
  value = aws_sqs_queue.autospotting_queue.url
}

output "sqs_source_rule_arns" {
  description = "EventBridge rule ARNs in the autospotting module that send messages to the SQS queue."
  value = concat(
    local.has_any_customer_accounts ? [aws_cloudwatch_event_rule.customer_account_registration[0].arn] : [],
    var.enable_cost_dashboard ? [aws_cloudwatch_event_rule.cost_collection[0].arn] : [],
    var.enable_risp_coverage ? [aws_cloudwatch_event_rule.risp_collection[0].arn] : [],
    var.enable_cost_dashboard ? [aws_cloudwatch_event_rule.invoice_generation[0].arn] : [],
    local.enable_saas_mode ? [aws_cloudwatch_event_rule.trial_expiration[0].arn] : [],
  )
}
