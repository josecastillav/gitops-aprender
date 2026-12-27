# 1. El DNS interno para los nombres de Key Vault
resource "azurerm_private_dns_zone" "kv" {
  name                = "privatelink.vaultcore.azure.net"
  resource_group_name = local.rg
}

# 2. Que red consulta ese DNS
resource "azurerm_private_dns_zone_virtual_network_link" "kv" {
  name                = "kv-en-spoke"
  private_dns_zone_id = azurerm_private_dns_zone.kv.id
  virtual_network_id  = azurerm_virtual_network.spoke.id
}

# 3. La IP interna de Key Vault
resource "azurerm_private_endpoint" "kv" {
  name                = "pe-kv"
  resource_group_name = local.rg
  location            = local.region
  subnet_id           = azurerm_subnet.privados.id

  private_service_connection {
    name                           = "kv"
    private_connection_resource_id = azurerm_key_vault.banco.id
    subresource_names              = ["vault"]
    is_manual_connection           = false
  }

  private_dns_zone_group {
    name                 = "kv"
    private_dns_zone_ids = [azurerm_private_dns_zone.kv.id]
  }
}
