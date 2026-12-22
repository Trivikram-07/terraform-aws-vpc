provider "aws" {
  region = "ca-west-1"
}

resource "aws_vpc" "viki_example" {
  cidr_block           = "10.0.0.0/16"
  instance_tenancy     = "default"
  enable_dns_hostnames = true

  tags = {
    Name = "viki-vpc"
  }
}