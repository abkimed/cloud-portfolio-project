variable "aws_region" {
  description = "AWS region to deploy into"
  type        = string
  default     = "us-east-1"
}

variable "project_name" {
  description = "Name prefix for all resources"
  type        = string
  default     = "cloud-portfolio"
}
variable "vpc_cidr" {
  description = "Address range for the VPC"
  type        = string
  default     = "10.0.0.0/16"
}

variable "container_port" {
  description = "Port the app listens on inside the container"
  type        = number
  default     = 8000
}

variable "image_tag" {
  description = "Image tag in ECR to deploy"
  type        = string
  default     = "manual-test"
}
