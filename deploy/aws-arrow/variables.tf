variable "instance_type" {
  type        = string
  description = "Graviton (arm64) instance type to launch"
  # 4 GB RAM; evaluating the dotfiles flake can exhaust 2 GB
  default = "t4g.medium"
}

variable "root_volume_size" {
  type        = number
  description = "Root volume size in GiB (the home-manager closure is ~8 GiB unpacked)"
  default     = 40
}

variable "username" {
  type        = string
  description = "Linux user to create and activate home-manager for"
  default     = "noah"
}

variable "flake" {
  type        = string
  description = "Flake reference for the home-manager configuration"
  default     = "github:nmasur/dotfiles#arrow"
}

variable "name" {
  type        = string
  description = "Name tag for the instance (used by the SSM SSH proxy command)"
  default     = "arrow"
}
