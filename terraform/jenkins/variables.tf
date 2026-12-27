variable "region" {
  type        = string
  description = "Region for Jenkins and the mgmt network. Kept apart from the env region so Jenkins doesn't use its vCPU quota"
  default     = "eu-central-1"
}

variable "az" {
  type    = string
  default = "eu-central-1a"
}

variable "vpc_cidr" {
  type    = string
  default = "10.0.0.0/16"
}

variable "public_subnet_cidr" {
  type        = string
  description = "NAT instance"
  default     = "10.0.1.0/24"
}

variable "app_subnet_cidr" {
  type        = string
  description = "Jenkins. The env security groups allow SSH from here (jenkins_cidr)"
  default     = "10.0.2.0/24"
}

variable "db_subnet_cidr" {
  type        = string
  description = "Not used yet, the network module always creates it"
  default     = "10.0.3.0/24"
}

variable "jenkins_instance_type" {
  type    = string
  default = "m7i-flex.large"
}
