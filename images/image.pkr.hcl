variable "aws_source_ami" {
  default = "amzn2-ami-kernel-5.10-hvm-*-x86_64-gp2"
}

variable "aws_instance_type" {
  default = "t2.small"
}

variable "ami_name" {
  default = "clixx-ami-51"
}

variable "component" {
  default = "clixx"
}

variable "aws_accounts" {
  type = list(string)
  default= ["924305315126", "436083576863"]
}

variable "ami_regions" {
  type = list(string)
  default =["us-east-1"]
}

variable "aws_region" {
  default = "us-east-1"
}

data "amazon-ami" "source_ami" {
  filters = {
    name                 = "${var.aws_source_ami}"
    root-device-type     = "ebs"
    virtualization-type  = "hvm"
    state                 = "available"
  }
  most_recent = true
  owners      = ["amazon"]
  region      = "${var.aws_region}"
}

source "amazon-ebs" "amazon_ebs" {
  ami_name                = "${var.ami_name}"
  ami_regions             = "${var.ami_regions}"
  ami_users               = "${var.aws_accounts}"
  snapshot_users          = "${var.aws_accounts}"
  encrypt_boot            = false
  instance_type           = "${var.aws_instance_type}"
  launch_block_device_mappings {
    delete_on_termination = true
    device_name           = "/dev/xvda"
    encrypted             = false
    volume_size           = 10
    volume_type           = "gp2"
  }
  region                  = "${var.aws_region}"
  source_ami              = "${data.amazon-ami.source_ami.id}"
  ssh_pty                 = true
  ssh_timeout             = "5m"
  ssh_username            = "ec2-user"
}

build {
  sources = ["source.amazon-ebs.amazon_ebs"]
  
  provisioner "file" {
    source      = "../scripts/clixx_key.pub"
    destination = "/tmp/clixx-packer.pub"
  }
  
  provisioner "shell" {
    script = "../scripts/setup_clixx.sh"
  }
}
