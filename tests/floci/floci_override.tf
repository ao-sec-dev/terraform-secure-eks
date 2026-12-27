# Points the complete example at Floci, a local AWS emulator, instead of AWS.
# run.sh copies this file next to the example in a scratch directory; it is
# never used against a real account.
provider "aws" {
  region                      = var.region
  access_key                  = "test"
  secret_key                  = "test"
  skip_credentials_validation = true
  skip_metadata_api_check     = true
  skip_requesting_account_id  = true

  endpoints {
    autoscaling = "http://localhost:4566"
    ec2         = "http://localhost:4566"
    eks         = "http://localhost:4566"
    iam         = "http://localhost:4566"
    kms         = "http://localhost:4566"
    logs        = "http://localhost:4566"
    sts         = "http://localhost:4566"
  }
}
