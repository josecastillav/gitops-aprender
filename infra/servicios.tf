# --- ACR: imagenes, solo por private endpoint ---
resource "azurerm_container_registry" "banco" {
  name                          = "acrbanco${var.sufijo}"
  resource_group_name           = local.rg
  location                      = local.region
  sku                           = "Premium"
  admin_enabled                 = false
  public_network_access_enabled = false
}

resource "azurerm_private_dns_zone" "acr" {
  name                = "privatelink.azurecr.io"
  resource_group_name = local.rg
}

resource "azurerm_private_dns_zone_virtual_network_link" "acr" {
  name                = "acr-en-spoke"
  private_dns_zone_id = azurerm_private_dns_zone.acr.id
  virtual_network_id  = azurerm_virtual_network.spoke.id
}

resource "azurerm_private_endpoint" "acr" {
  name                = "pe-acr"
  resource_group_name = local.rg
  location            = local.region
  subnet_id           = azurerm_subnet.privados.id

  private_service_connection {
    name                           = "acr"
    private_connection_resource_id = azurerm_container_registry.banco.id
    subresource_names              = ["registry"]
    is_manual_connection           = false
  }

  private_dns_zone_group {
    name                 = "acr"
    private_dns_zone_ids = [azurerm_private_dns_zone.acr.id]
  }
}

resource "azurerm_role_assignment" "nodos_bajan_imagenes" {
  scope                = azurerm_container_registry.banco.id
  role_definition_name = "AcrPull"
  principal_id         = azurerm_kubernetes_cluster.banco.kubelet_identity[0].object_id
  principal_type       = "ServicePrincipal"
}

# --- Key Vault ---
resource "azurerm_key_vault" "banco" {
  name                       = "kv-banco-${var.sufijo}"
  resource_group_name        = local.rg
  location                   = local.region
  tenant_id                  = data.azurerm_client_config.actual.tenant_id
  sku_name                   = "standard"
  rbac_authorization_enabled = true
  soft_delete_retention_days = 7
  #}

  # Solo la red interna y mi IP de administrador
  network_acls {
    default_action = "Deny"
    bypass         = "AzureServices"
    ip_rules       = ["${var.mi_ip}/32"]
  }
}
resource "azurerm_role_assignment" "admin_kv" {
  scope                = azurerm_key_vault.banco.id
  role_definition_name = "Key Vault Administrator"
  principal_id         = var.admin_object_id
  principal_type       = "User"
}

# --- Workload Identity: la identidad propia de la aplicacion web ---
resource "azurerm_user_assigned_identity" "web" {
  name                = "id-web"
  resource_group_name = local.rg
  location            = local.region
}

resource "azurerm_federated_identity_credential" "web" {
  name                      = "web-en-aks"
  user_assigned_identity_id = azurerm_user_assigned_identity.web.id
  issuer                    = azurerm_kubernetes_cluster.banco.oidc_issuer_url
  subject                   = "system:serviceaccount:banco:web"
  audience                  = ["api://AzureADTokenExchange"]
}

resource "azurerm_role_assignment" "web_lee_secretos" {
  scope                = azurerm_key_vault.banco.id
  role_definition_name = "Key Vault Secrets User"
  principal_id         = azurerm_user_assigned_identity.web.principal_id
  principal_type       = "ServicePrincipal"
}

output "web_client_id" {
  value = azurerm_user_assigned_identity.web.client_id
}

output "tenant_id" {
  value = data.azurerm_client_config.actual.tenant_id
}
