locals {
  # workspace = dev / staging / prod
  name  = "ritesh-node-app-${terraform.workspace}"
  count = terraform.workspace == "prod" ? 2 : 1
}
