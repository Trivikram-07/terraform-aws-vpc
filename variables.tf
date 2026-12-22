variable "aws_region" {
  description = "AWS region to deploy resources"
  type        = string
}

variable "project_name" {
  description = "Prefix used for naming all AWS resources"
  type        = string
}

variable "vpc_cidr" {
  description = "CIDR block for the VPC"
  type        = string
}

variable "public_subnet_cidr" {
  description = "CIDR block for the public subnet"
  type        = string
}

variable "private_subnet_cidr" {
  description = "CIDR block for the private subnet"
  type        = string
}

variable "internet_cidr" {
  description = "CIDR block representing all internet traffic"
  type        = string
}

variable "instance_type" {
  description = "EC2 instance type for both servers"
  type        = string
}

variable "ami_owner" {
  description = "Canonical AWS account ID for Ubuntu AMIs"
  type        = string
}

variable "ami_name_filter" {
  description = "AMI name pattern for Ubuntu 24.04"
  type        = string
}

variable "ami_architecture" {
  description = "CPU architecture for the AMI"
  type        = string
}

variable "ami_virtualization_type" {
  description = "Virtualization type for the AMI"
  type        = string
}

variable "key_algorithm" {
  description = "Encryption algorithm for SSH keys"
  type        = string
}

variable "rsa_bits" {
  description = "RSA key bit length"
  type        = number
}

variable "pem_file_permission" {
  description = "Local file permissions for generated private keys"
  type        = string
}

variable "ssh_port" {
  description = "TCP port used for SSH access"
  type        = number
}

variable "ssh_allowed_cidr" {
  description = "Your public IPv4 address followed by /32"
  type        = string

  validation {
    condition     = can(cidrhost(var.ssh_allowed_cidr, 0))
    error_message = "Enter a valid CIDR such as 203.0.113.10/32."
  }
}
