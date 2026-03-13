# IP publique de la VM
output "vm_public_ip" {
  description = "Adresse IP publique de la machine virtuelle"
  value       = azurerm_public_ip.vm.ip_address
}

output "vm_ssh_command" {
  description = "Commande SSH pour se connecter à la VM"
  value       = "ssh ${var.admin_username}@${azurerm_public_ip.vm.ip_address}"
}

output "flask_app_url" {
  description = "URL de l'application Flask"
  value       = "http://${azurerm_public_ip.vm.ip_address}:5000"
}

# Informations sur le stockage
output "storage_account_name" {
  description = "Nom du compte de stockage Azure"
  value       = azurerm_storage_account.main.name
}

output "storage_primary_endpoint" {
  description = "Endpoint principal du stockage Blob"
  value       = azurerm_storage_account.main.primary_blob_endpoint
}

output "storage_containers" {
  description = "Noms des containers de stockage"
  value = {
    files  = azurerm_storage_container.files.name
    logs   = azurerm_storage_container.logs.name
    images = azurerm_storage_container.images.name
  }
}

# Informations sur la base de données (locale sur la VM)
output "db_connection_string" {
  description = "Chaîne de connexion PostgreSQL (locale sur la VM)"
  value       = "postgresql://${var.db_admin_login}:${var.db_admin_password}@localhost/${var.project_name}_db"
  sensitive   = true
}

output "resource_group_name" {
  description = "Nom du resource group"
  value       = azurerm_resource_group.main.name
}
