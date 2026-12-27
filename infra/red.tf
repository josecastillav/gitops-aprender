resource "azurerm_virtual_network" "hub" {
  name                = "vnet-hub"
  resource_group_name = local.rg
  location            = local.region
  address_space       = ["10.10.0.0/16"]
}

resource "azurerm_virtual_network" "spoke" {
  name                = "vnet-spoke"
  resource_group_name = local.rg
  location            = local.region
  address_space       = ["10.20.0.0/16"]
}

# Subredes del hub: los tres nombres son obligatorios, Azure los exige asi.
resource "azurerm_subnet" "firewall" {
  name                 = "AzureFirewallSubnet"
  resource_group_name  = local.rg
  virtual_network_name = azurerm_virtual_network.hub.name
  address_prefixes     = ["10.10.0.0/26"]
}

resource "azurerm_subnet" "firewall_admin" {
  name                 = "AzureFirewallManagementSubnet"
  resource_group_name  = local.rg
  virtual_network_name = azurerm_virtual_network.hub.name
  address_prefixes     = ["10.10.0.64/26"]
}

resource "azurerm_subnet" "bastion" {
  name                 = "AzureBastionSubnet"
  resource_group_name  = local.rg
  virtual_network_name = azurerm_virtual_network.hub.name
  address_prefixes     = ["10.10.0.128/26"]
}

# Subredes del spoke.
resource "azurerm_subnet" "nodos" {
  name                 = "snet-nodos"
  resource_group_name  = local.rg
  virtual_network_name = azurerm_virtual_network.spoke.name
  address_prefixes     = ["10.20.1.0/24"]
}

resource "azurerm_subnet" "appgw" {
  name                 = "snet-appgw"
  resource_group_name  = local.rg
  virtual_network_name = azurerm_virtual_network.spoke.name
  address_prefixes     = ["10.20.2.0/24"]
}

resource "azurerm_subnet" "privados" {
  name                 = "snet-privados"
  resource_group_name  = local.rg
  virtual_network_name = azurerm_virtual_network.spoke.name
  address_prefixes     = ["10.20.3.0/24"]
}

# El peering se crea dos veces: uno por cada sentido.
resource "azurerm_virtual_network_peering" "hub_a_spoke" {
  name                      = "hub-a-spoke"
  resource_group_name       = local.rg
  virtual_network_name      = azurerm_virtual_network.hub.name
  remote_virtual_network_id = azurerm_virtual_network.spoke.id
  allow_forwarded_traffic   = true
}

resource "azurerm_virtual_network_peering" "spoke_a_hub" {
  name                      = "spoke-a-hub"
  resource_group_name       = local.rg
  virtual_network_name      = azurerm_virtual_network.spoke.name
  remote_virtual_network_id = azurerm_virtual_network.hub.id
  allow_forwarded_traffic   = true
}
