variable "name_prefix" {
  type = string
}

variable "vpc_cidr" {
  type = string
}

variable "az" {
  type = string
}

variable "public_subnet_cidr" {
  type = string
}

variable "app_subnet_cidr" {
  type = string
}

variable "db_subnet_cidr" {
  type = string
}

variable "nat_instance_type" {
  type    = string
  default = "t3.micro"
}
