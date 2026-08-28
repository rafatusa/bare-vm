variable "project_name" {
  description = "Branch-scoped project name; used as the prefix for all cloud resources."
  type        = string
}

variable "region" {
  description = "AWS region to deploy into."
  type        = string
  default     = "us-east-1"
}

variable "ssh_public_key" {
  description = "OpenSSH public key registered as the instance key pair. Supplied by the platform via TF_VAR_ssh_public_key."
  type        = string
}

variable "instance_type" {
  description = "EC2 instance type for the VM."
  type        = string
  default     = "t3.micro"
}

variable "ssh_ingress_cidr" {
  description = "CIDR allowed to reach SSH (port 22). Narrow this to your own IP for a hardened deployment."
  type        = string
  default     = "0.0.0.0/0"
}
