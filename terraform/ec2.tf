resource "aws_key_pair" "my_key_pair" {
  key_name   = var.key_name
  public_key = file("bankapp-automate-key.pub")
}

resource "aws_default_vpc" "default" {
  # This resource will create a default VPC in the specified region if it doesn't exist
}

resource "aws_security_group" "allow_user_to_connect" {
  name        = "bankapp-security-group"
  description = "Security group for BankApp EC2 instance"
  vpc_id      = aws_default_vpc.default.id

  ingress {
    from_port   = 22
    to_port     = 22
    protocol    = "tcp"
    cidr_blocks = ["0.0.0.0/0"]
    }

    ingress {
    from_port   = 80
    to_port     = 80
    protocol    = "tcp"
    cidr_blocks = ["0.0.0.0/0"]
    }

    ingress {
    from_port   = 443
    to_port     = 443
    protocol    = "tcp"
    cidr_blocks = ["0.0.0.0/0"]
    }

    egress {
    from_port   = 0
    to_port     = 0
    protocol    = "-1"
    cidr_blocks = ["0.0.0.0/0"]
    }

    tags = {
    Name = "bankapp-security-group"
    }   
}

resource "aws_instance" "bankapp_instance" {
  ami           = var.ami_id
  instance_type = var.instance_type
  key_name      = aws_key_pair.my_key_pair.key_name
  security_groups = [aws_security_group.allow_user_to_connect.name]

  tags = {
    Name        = "BankApp-Instance"
    Environment = var.my_enviroment
  }

  root_block_device {
    volume_size = 20
    volume_type = "gp3"
  }
}