# Remote state (local Terraform CLI workflow only).
#
# Uncomment the backend block below after running:
#   cd ../../bootstrap && terraform init && terraform apply -var=...
# then replace the bucket name with the bootstrap output and run
#   terraform init -migrate-state
#
# The GCS backend provides state locking natively - no lock table required.
#
# Do NOT enable this when deploying through Infrastructure Manager: Infra
# Manager stores and locks state itself, and its deploy script excludes
# this file.

# terraform {
#   backend "gcs" {
#     bucket = "your-state-bucket-name"
#     prefix = "dev"
#   }
# }
