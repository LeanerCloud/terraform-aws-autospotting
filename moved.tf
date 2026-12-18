# 1.3 -> 1.4: module "aws_lambda_function" (modules/lambda) became module "autospotting" (modules/autospotting).
moved {
  from = module.aws_lambda_function
  to   = module.autospotting
}

moved {
  from = module.autospotting.aws_ecs_cluster.autospotting
  to   = module.autospotting.aws_ecs_cluster.autospotting[0]
}

moved {
  from = module.autospotting.aws_ecs_cluster_capacity_providers.example
  to   = module.autospotting.aws_ecs_cluster_capacity_providers.example[0]
}

moved {
  from = module.autospotting.aws_ecs_task_definition.autospotting_task_definition
  to   = module.autospotting.aws_ecs_task_definition.autospotting_task_definition[0]
}

moved {
  from = module.autospotting.aws_cloudwatch_event_rule.event_rule
  to   = module.autospotting.aws_cloudwatch_event_rule.event_rule[0]
}

moved {
  from = module.autospotting.aws_cloudwatch_event_target.ecs_scheduled_task
  to   = module.autospotting.aws_cloudwatch_event_target.ecs_scheduled_task[0]
}

moved {
  from = module.autospotting.aws_cloudwatch_log_group.autospotting
  to   = module.autospotting.aws_cloudwatch_log_group.autospotting[0]
}
