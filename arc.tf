# ==================================================
# TERRAFORM PROVIDERS
# ==================================================

terraform {
  required_providers {
    aws = {
      source = "hashicorp/aws"
    }

    tls = {
      source = "hashicorp/tls"
    }

    local = {
      source = "hashicorp/local"
    }
  }
}

provider "aws" {
  region = "ca-west-1"
}


# ==================================================
# VPC
# ==================================================

resource "aws_vpc" "new_vpc" {
  cidr_block           = "10.0.0.0/16"
  instance_tenancy     = "default"
  enable_dns_hostnames = true

  tags = {
    Name = "viki_vpc"
  }
}


# ==================================================
# INTERNET GATEWAY
# ==================================================

resource "aws_internet_gateway" "viki_igw" {
  vpc_id = aws_vpc.new_vpc.id

  tags = {
    Name = "viki1-igw"
  }
}


# ==================================================
# PUBLIC SUBNET
# ==================================================

resource "aws_subnet" "viki_public_subnet" {
  vpc_id                  = aws_vpc.new_vpc.id
  cidr_block              = "10.0.1.0/24"
  map_public_ip_on_launch = true

  tags = {
    Name = "viki-public-subnet"
  }
}


# ==================================================
# PRIVATE SUBNET
# ==================================================

resource "aws_subnet" "viki_private_subnet" {
  vpc_id                  = aws_vpc.new_vpc.id
  cidr_block              = "10.0.2.0/24"
  map_public_ip_on_launch = false

  tags = {
    Name = "viki-private-subnet"
  }
}


# ==================================================
# PUBLIC ROUTE TABLE
# ==================================================

resource "aws_route_table" "viki_public_rt" {
  vpc_id = aws_vpc.new_vpc.id

  route {
    cidr_block = "0.0.0.0/0"
    gateway_id = aws_internet_gateway.viki_igw.id
  }

  tags = {
    Name = "viki-public-routetable"
  }
}


# ==================================================
# PUBLIC SUBNET ASSOCIATION
# ==================================================

resource "aws_route_table_association" "viki_public_association" {
  subnet_id      = aws_subnet.viki_public_subnet.id
  route_table_id = aws_route_table.viki_public_rt.id
}


# ==================================================
# ELASTIC IP
# ==================================================

resource "aws_eip" "viki_nat_eip" {
  domain = "vpc"

  tags = {
    Name = "viki-nat-eip"
  }
}


# ==================================================
# NAT GATEWAY
# ==================================================

resource "aws_nat_gateway" "viki_nat" {
  allocation_id = aws_eip.viki_nat_eip.id
  subnet_id     = aws_subnet.viki_public_subnet.id

  depends_on = [aws_internet_gateway.viki_igw]

  tags = {
    Name = "viki-nat-gateway"
  }
}


# ==================================================
# PRIVATE ROUTE TABLE
# ==================================================

resource "aws_route_table" "viki_private_rt" {
  vpc_id = aws_vpc.new_vpc.id

  tags = {
    Name = "viki-private-rt"
  }
}


# ==================================================
# PRIVATE NAT ROUTE
# ==================================================

resource "aws_route" "viki_private_nat_route" {
  route_table_id         = aws_route_table.viki_private_rt.id
  destination_cidr_block = "0.0.0.0/0"
  nat_gateway_id         = aws_nat_gateway.viki_nat.id
}


# ==================================================
# PRIVATE SUBNET ASSOCIATION
# ==================================================

resource "aws_route_table_association" "viki_private_association" {
  subnet_id      = aws_subnet.viki_private_subnet.id
  route_table_id = aws_route_table.viki_private_rt.id
}


# ==================================================
# UBUNTU AMI
# ==================================================

data "aws_ami" "ubuntu" {
  most_recent = true
  owners      = ["099720109477"]

  filter {
    name   = "name"
    values = ["ubuntu/images/hvm-ssd-gp3/ubuntu-noble-24.04-amd64-server-*"]
  }

  filter {
    name   = "architecture"
    values = ["x86_64"]
  }

  filter {
    name   = "virtualization-type"
    values = ["hvm"]
  }
}


# ==================================================
# GENERATE PUBLIC EC2 SSH KEY
# ==================================================

resource "tls_private_key" "public_key" {
  algorithm = "RSA"
  rsa_bits  = 4096
}

resource "aws_key_pair" "viki_public_key" {
  key_name   = "viki-public-key"
  public_key = tls_private_key.public_key.public_key_openssh
}

resource "local_sensitive_file" "public_pem" {
  content         = tls_private_key.public_key.private_key_pem
  filename        = "${path.module}/viki-public-key.pem"
  file_permission = "0600"
}


# ==================================================
# GENERATE PRIVATE EC2 SSH KEY
# ==================================================

resource "tls_private_key" "private_key" {
  algorithm = "RSA"
  rsa_bits  = 4096
}

resource "aws_key_pair" "viki_private_key" {
  key_name   = "viki-private-key"
  public_key = tls_private_key.private_key.public_key_openssh
}

resource "local_sensitive_file" "private_pem" {
  content         = tls_private_key.private_key.private_key_pem
  filename        = "${path.module}/viki-private-key.pem"
  file_permission = "0600"
}


# ==================================================
# PUBLIC SECURITY GROUP
# ==================================================

resource "aws_security_group" "viki_public_sg" {
  name        = "viki-public-sg"
  description = "Security group for public EC2"
  vpc_id      = aws_vpc.new_vpc.id

  ingress {
    description = "SSH access"
    from_port   = 22
    to_port     = 22
    protocol    = "tcp"
    cidr_blocks = [var.ssh_allowed_cidr]
  }

  egress {
    from_port   = 0
    to_port     = 0
    protocol    = "-1"
    cidr_blocks = ["0.0.0.0/0"]
  }

  tags = {
    Name = "viki-public-sg"
  }
}


# ==================================================
# PRIVATE SECURITY GROUP
# ==================================================

resource "aws_security_group" "viki_private_sg" {
  name        = "viki-private-sg"
  description = "SSH access from public EC2"
  vpc_id      = aws_vpc.new_vpc.id

  ingress {
    description     = "SSH from public EC2"
    from_port       = 22
    to_port         = 22
    protocol        = "tcp"
    security_groups = [aws_security_group.viki_public_sg.id]
  }

  egress {
    from_port   = 0
    to_port     = 0
    protocol    = "-1"
    cidr_blocks = ["0.0.0.0/0"]
  }

  tags = {
    Name = "viki-private-sg"
  }
}


# ==================================================
# PUBLIC EC2
# ==================================================

resource "aws_instance" "viki_public_ec2" {
  ami                         = data.aws_ami.ubuntu.id
  instance_type               = "t3.micro"
  subnet_id                   = aws_subnet.viki_public_subnet.id
  vpc_security_group_ids      = [aws_security_group.viki_public_sg.id]
  associate_public_ip_address = true

  key_name = aws_key_pair.viki_public_key.key_name

  tags = {
    Name = "viki-public-ec2"
  }
}


# ==================================================
# PRIVATE EC2
# ==================================================

resource "aws_instance" "viki_private_ec2" {
  ami                         = data.aws_ami.ubuntu.id
  instance_type               = "t3.micro"
  subnet_id                   = aws_subnet.viki_private_subnet.id
  vpc_security_group_ids      = [aws_security_group.viki_private_sg.id]
  associate_public_ip_address = false

  key_name = aws_key_pair.viki_private_key.key_name

  tags = {
    Name = "viki-private-ec2"
  }
}


# ==================================================
# SSH ACCESS VARIABLE
# ==================================================

variable "ssh_allowed_cidr" {
  description = "Your public IPv4 address followed by /32"
  type        = string

  validation {
    condition     = can(cidrhost(var.ssh_allowed_cidr, 0))
    error_message = "Enter a valid CIDR such as 203.0.113.10/32."
  }
}


# ==================================================
# OUTPUTS
# ==================================================

output "public_ec2_ip" {
  value = aws_instance.viki_public_ec2.public_ip
}

output "private_ec2_ip" {
  value = aws_instance.viki_private_ec2.private_ip
}