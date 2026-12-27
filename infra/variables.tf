variable "sufijo" {
  description = "Numero que hace unicos los nombres globales"
  type        = string
}

variable "admin_object_id" {
  description = "Tu usuario en Entra ID"
  type        = string
}

variable "mi_ip" {
  description = "IP publica de tu casa, sin /32"
  type        = string
}

variable "con_bastion" {
  description = "Crear Azure Bastion (usa una IP publica mas)"
  type        = bool
  default     = true
}

variable "tamano_usuario" {
  description = "Tamano de los nodos del pool de usuario"
  type        = string
  default     = "Standard_D2s_v4"
}

# El grupo lo creas tu con az: aqui solo se lee.
data "azurerm_resource_group" "banco" {
  name = "rg-banco-aks"
}

data "azurerm_client_config" "actual" {}

locals {
  rg     = data.azurerm_resource_group.banco.name
  region = data.azurerm_resource_group.banco.location
}
