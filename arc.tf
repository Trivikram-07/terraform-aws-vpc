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
    backend "s3" {
    bucket       = "viki-backend-bucket"
    key          = "vpc-project/terraform.tfstate"
    region       = "ca-west-1"
    encrypt      = true
    use_lockfile = true
  }
}

provider "aws" {
  region = var.aws_region
}


# ==================================================
# VPC
# ==================================================

resource "aws_vpc" "new_vpc" {
  cidr_block           = var.vpc_cidr
  instance_tenancy     = "default"
  enable_dns_hostnames = true

  tags = {
    Name = "${var.project_name}_vpc"
  }
}


# ==================================================
# INTERNET GATEWAY
# ==================================================

resource "aws_internet_gateway" "viki_igw" {
  vpc_id = aws_vpc.new_vpc.id

  tags = {
    Name = "${var.project_name}-igw"
  }
}


# ==================================================
# PUBLIC SUBNET
# ==================================================

resource "aws_subnet" "viki_public_subnet" {
  vpc_id                  = aws_vpc.new_vpc.id
  cidr_block              = var.public_subnet_cidr
  map_public_ip_on_launch = true

  tags = {
    Name = "${var.project_name}-public-subnet"
  }
}


# ==================================================
# PRIVATE SUBNET
# ==================================================

resource "aws_subnet" "viki_private_subnet" {
  vpc_id                  = aws_vpc.new_vpc.id
  cidr_block              = var.private_subnet_cidr
  map_public_ip_on_launch = false

  tags = {
    Name = "${var.project_name}-private-subnet"
  }
}


# ==================================================
# PUBLIC ROUTE TABLE
# ==================================================

resource "aws_route_table" "viki_public_rt" {
  vpc_id = aws_vpc.new_vpc.id

  route {
    cidr_block = var.internet_cidr
    gateway_id = aws_internet_gateway.viki_igw.id
  }

  tags = {
    Name = "${var.project_name}-public-routetable"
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
    Name = "${var.project_name}-nat-eip"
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
    Name = "${var.project_name}-nat-gateway"
  }
}


# ==================================================
# PRIVATE ROUTE TABLE
# ==================================================

resource "aws_route_table" "viki_private_rt" {
  vpc_id = aws_vpc.new_vpc.id

  tags = {
    Name = "${var.project_name}-private-rt"
  }
}


# ==================================================
# PRIVATE NAT ROUTE
# ==================================================

resource "aws_route" "viki_private_nat_route" {
  route_table_id         = aws_route_table.viki_private_rt.id
  destination_cidr_block = var.internet_cidr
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
  owners      = [var.ami_owner]

  filter {
    name   = "name"
    values = [var.ami_name_filter]
  }

  filter {
    name   = "architecture"
    values = [var.ami_architecture]
  }

  filter {
    name   = "virtualization-type"
    values = [var.ami_virtualization_type]
  }
}


# ==================================================
# GENERATE PUBLIC EC2 SSH KEY
# ==================================================

resource "tls_private_key" "public_key" {
  algorithm = var.key_algorithm
  rsa_bits  = var.rsa_bits
}

resource "aws_key_pair" "viki_public_key" {
  key_name   = "${var.project_name}-public-key"
  public_key = tls_private_key.public_key.public_key_openssh
}

resource "local_sensitive_file" "public_pem" {
  content         = tls_private_key.public_key.private_key_pem
  filename        = "${path.module}/${var.project_name}-public-key.pem"
  file_permission = var.pem_file_permission
}


# ==================================================
# GENERATE PRIVATE EC2 SSH KEY
# ==================================================

resource "tls_private_key" "private_key" {
  algorithm = var.key_algorithm
  rsa_bits  = var.rsa_bits
}

resource "aws_key_pair" "viki_private_key" {
  key_name   = "${var.project_name}-private-key"
  public_key = tls_private_key.private_key.public_key_openssh
}

resource "local_sensitive_file" "private_pem" {
  content         = tls_private_key.private_key.private_key_pem
  filename        = "${path.module}/${var.project_name}-private-key.pem"
  file_permission = var.pem_file_permission
}


# ==================================================
# PUBLIC SECURITY GROUP
# ==================================================

resource "aws_security_group" "viki_public_sg" {
  name        = "${var.project_name}-public-sg"
  description = "Security group for public EC2"
  vpc_id      = aws_vpc.new_vpc.id

  ingress {
    description = "SSH access"
    from_port   = var.ssh_port
    to_port     = var.ssh_port
    protocol    = "tcp"
    cidr_blocks = [var.ssh_allowed_cidr]
  }

  egress {
    from_port   = 0
    to_port     = 0
    protocol    = "-1"
    cidr_blocks = [var.internet_cidr]
  }

  tags = {
    Name = "${var.project_name}-public-sg"
  }
}


# ==================================================
# PRIVATE SECURITY GROUP
# ==================================================

resource "aws_security_group" "viki_private_sg" {
  name        = "${var.project_name}-private-sg"
  description = "SSH access from public EC2"
  vpc_id      = aws_vpc.new_vpc.id

  ingress {
    description     = "SSH from public EC2"
    from_port       = var.ssh_port
    to_port         = var.ssh_port
    protocol        = "tcp"
    security_groups = [aws_security_group.viki_public_sg.id]
  }

  egress {
    from_port   = 0
    to_port     = 0
    protocol    = "-1"
    cidr_blocks = [var.internet_cidr]
  }

  tags = {
    Name = "${var.project_name}-private-sg"
  }
}


# ==================================================
# PUBLIC EC2
# ==================================================

resource "aws_instance" "viki_public_ec2" {
  ami                         = data.aws_ami.ubuntu.id
  instance_type               = var.instance_type
  subnet_id                   = aws_subnet.viki_public_subnet.id
  vpc_security_group_ids      = [aws_security_group.viki_public_sg.id]
  associate_public_ip_address = true

  key_name = aws_key_pair.viki_public_key.key_name

  tags = {
    Name = "${var.project_name}-public-ec2"
  }
}


# ==================================================
# PRIVATE EC2
# ==================================================

resource "aws_instance" "viki_private_ec2" {
  ami                         = data.aws_ami.ubuntu.id
  instance_type               = var.instance_type
  subnet_id                   = aws_subnet.viki_private_subnet.id
  vpc_security_group_ids      = [aws_security_group.viki_private_sg.id]
  associate_public_ip_address = false

  key_name = aws_key_pair.viki_private_key.key_name

  tags = {
    Name = "${var.project_name}-private-ec2"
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
