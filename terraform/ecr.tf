resource "aws_ecr_repository" "app" {
  name         = local.name
  force_delete = terraform.workspace != "prod"

  image_scanning_configuration {
    scan_on_push = true
  }
}
