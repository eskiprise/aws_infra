# The first of every month, early in the morning in Kyiv, the API Lambda sends every
# treasurer a private Telegram message: who took part in last month's games, and how much
# each is asked to pay. The Lambda tells this event from an HTTP request by its `task`
# field (ttrpg_website2/backend/src/handlers/api.ts) and does the same work as the
# "Надіслати мені в Telegram" button on /treasurer.
#
# EventBridge rules run on UTC: 08:00 UTC is 10:00 in Kyiv in winter (UTC+2) and 11:00 in
# summer (UTC+3). Either way the month has long since ended there.
#
# Run it again by hand (Lambda console → Test) with
#   {"task": "monthlyTreasurerReport", "month": "2026-11", "force": true}
# `month` picks the month, `force` sends it even if that month was already sent.

resource "aws_cloudwatch_event_rule" "monthly_treasurer_report" {
  name                = "${var.function_name}-monthly-treasurer-report"
  description         = "First of the month: send the treasurers the list of who played last month"
  schedule_expression = "cron(0 8 1 * ? *)"
}

resource "aws_cloudwatch_event_target" "monthly_treasurer_report" {
  rule      = aws_cloudwatch_event_rule.monthly_treasurer_report.name
  target_id = "monthly-treasurer-report"
  arn       = module.lambda_function.lambda_function_arn
  input     = jsonencode({ task = "monthlyTreasurerReport" })
}

resource "aws_lambda_permission" "events_monthly_treasurer_report" {
  statement_id  = "AllowMonthlyTreasurerReport"
  action        = "lambda:InvokeFunction"
  function_name = module.lambda_function.lambda_function_name
  principal     = "events.amazonaws.com"
  source_arn    = aws_cloudwatch_event_rule.monthly_treasurer_report.arn
}
