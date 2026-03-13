# Azure Authentication
variable "subscription_id" {
  description = "Azure Subscription ID"
  type        = string
}

# General Settings
variable "location" {
  description = "Azure region"
  type        = string
  default     = "swedencentral"
}

variable "project_name" {
  description = "Nom du projet (utilisé comme préfixe)"
  type        = string
  default     = "flaskapp"
}

variable "environment" {
  description = "Environnement (dev, staging, prod)"
  type        = string
  default     = "dev"
}

# VM Settings
variable "vm_size" {
  description = "Taille de la VM Azure"
  type        = string
  default     = "Standard_B1s"
}

variable "admin_username" {
  description = "Nom d'utilisateur administrateur de la VM"
  type        = string
  default     = "azureuser"
}

variable "admin_password" {
  description = "Mot de passe administrateur de la VM"
  type        = string
  sensitive   = true
}

variable "os_image" {
  description = "Image OS pour la VM"
  type = object({
    publisher = string
    offer     = string
    sku       = string
    version   = string
  })
  default = {
    publisher = "Canonical"
    offer     = "0001-com-ubuntu-server-jammy"
    sku       = "22_04-lts-gen2"
    version   = "latest"
  }
}

# Storage Settings
variable "storage_account_tier" {
  description = "Tier du compte de stockage (Standard ou Premium)"
  type        = string
  default     = "Standard"
}

variable "storage_replication_type" {
  description = "Type de réplication du stockage"
  type        = string
  default     = "LRS"
}

# Database Settings
variable "db_admin_login" {
  description = "Login administrateur de la base de données"
  type        = string
  default     = "dbadmin"
}

variable "db_admin_password" {
  description = "Mot de passe administrateur de la base de données"
  type        = string
  sensitive   = true
}

variable "db_sku" {
  description = "SKU du serveur PostgreSQL"
  type        = string
  default     = "B_Standard_B1ms"
}

# Network Settings
variable "allowed_ssh_ip" {
  description = "Adresse IP autorisée pour SSH (votre IP publique)"
  type        = string
  default     = "*"
}
