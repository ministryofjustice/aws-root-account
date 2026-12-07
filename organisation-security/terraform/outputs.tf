# Organisation CloudTrail: inputs for the Wiz CloudTrail connector
output "organisation_cloudtrail_bucket_name" {
  value       = module.organisation_cloudtrail_s3_bucket.s3_bucket_id
  description = "S3 bucket receiving organisation CloudTrail log files"
}

output "organisation_cloudtrail_wiz_queue_url" {
  value       = module.organisation_cloudtrail_wiz_sqs.queue_url
  description = "SQS queue Wiz reads new-log-file notifications from"
}

output "organisation_cloudtrail_sns_topic_arn" {
  value       = module.organisation_cloudtrail_sns.topic_arn
  description = "SNS topic receiving the bucket's new-log-file notifications"
}

output "organisation_cloudtrail_arn" {
  value       = local.organisation_cloudtrail_arn
  description = "Organisation CloudTrail ARN"
}

output "cortex_stackset_name" {
  value       = one(module.cortex_stackset[*].cortex_stackset_name)
  description = "Cortex Cloud StackSet name; null while no OU is targeted."
}

output "cortex_target_ou_paths" {
  value       = one(module.cortex_stackset[*].cortex_target_ou_paths)
  description = "OU name paths Cortex Cloud is deployed to; null while none."
}

output "cortex_registration_role_arn" {
  value       = one(module.cortex_registration_role[*].arn)
  description = "Cortex Cloud registration role ARN (manual_details.role_arn); null while disabled."
}
