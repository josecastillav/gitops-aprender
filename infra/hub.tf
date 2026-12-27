resource "azurerm_public_ip" "firewall" {
  name                = "pip-firewall"
  resource_group_name = local.rg
  location            = local.region
  allocation_method   = "Static"
  sku                 = "Standard"
}

resource "azurerm_public_ip" "firewall_admin" {
  name                = "pip-firewall-admin"
  resource_group_name = local.rg
  location            = local.region
  allocation_method   = "Static"
  sku                 = "Standard"
}

resource "azurerm_firewall_policy" "salida" {
  name                = "fwp-salida"
  resource_group_name = local.rg
  location            = local.region
  sku                 = "Basic"
}

resource "azurerm_firewall" "hub" {
  name                = "fw-hub"
  resource_group_name = local.rg
  location            = local.region
  sku_name            = "AZFW_VNet"
  sku_tier            = "Basic"
  firewall_policy_id  = azurerm_firewall_policy.salida.id

  ip_configuration {
    name                 = "datos"
    subnet_id            = azurerm_subnet.firewall.id
    public_ip_address_id = azurerm_public_ip.firewall.id
  }

  management_ip_configuration {
    name                 = "administracion"
    subnet_id            = azurerm_subnet.firewall_admin.id
    public_ip_address_id = azurerm_public_ip.firewall_admin.id
  }
}

# Todo lo que no esta aqui, el Firewall lo bloquea.
resource "azurerm_firewall_policy_rule_collection_group" "aks" {
  name               = "salida-aks"
  firewall_policy_id = azurerm_firewall_policy.salida.id
  priority           = 200

  network_rule_collection {
    name     = "red"
    priority = 100
    action   = "Allow"

    rule {
      name                  = "api-de-kubernetes"
      protocols             = ["TCP"]
      source_addresses      = ["10.20.1.0/24"]
      destination_addresses = ["AzureCloud.${local.region}"]
      destination_ports     = ["443"]
    }

    rule {
      name                  = "azure-files"
      protocols             = ["TCP"]
      source_addresses      = ["10.20.1.0/24"]
      destination_addresses = ["Storage.${local.region}"]
      destination_ports     = ["445"]
    }
  }

  application_rule_collection {
    name     = "nombres"
    priority = 200
    action   = "Allow"

    rule {
      name                  = "lo-que-aks-necesita"
      source_addresses      = ["10.20.1.0/24"]
      destination_fqdn_tags = ["AzureKubernetesService"]
      protocols {
        type = "Http"
        port = 80
      }
      protocols {
        type = "Https"
        port = 443
      }
    }

    rule {
      name             = "git-e-imagenes-de-argocd"
      source_addresses = ["10.20.1.0/24"]
      destination_fqdns = [
        "github.com",
        "pypi.org",
        "ghcr.io",
        "pkg-containers.githubusercontent.com",
        "quay.io",
        "*.quay.io",
        "public.ecr.aws",
        "*.cloudfront.net",
      ]
      protocols {
        type = "Https"
        port = 443
      }
    }

    rule {
      name             = "servicios-de-azure"
      source_addresses = ["10.20.1.0/24"]
      destination_fqdns = [
        "*.vault.azure.net",
        "login.microsoftonline.com",
        "management.azure.com",
        "*.blob.core.windows.net",
        "data.policy.core.windows.net",
        "store.policy.core.windows.net",
        "dc.services.visualstudio.com",
        "*.cloud.defender.microsoft.com",
        "*.ods.opinsights.azure.com",
        "*.oms.opinsights.azure.com",
        "*.monitoring.azure.com",
        "*.monitor.azure.com",
        "*.dp.kubernetesconfiguration.azure.com",
        "*.azurecr.io",
      ]
      protocols {
        type = "Https"
        port = 443
      }
    }

    # Lista que pide la documentacion de AKS Backup.
    rule {
      name             = "respaldo"
      source_addresses = ["10.20.1.0/24"]
      destination_fqdns = [
        "*.microsoft.com",
        "*.azure.com",
        "*.digicert.com",
        "*.geotrust.com",
        "ocsp.msocsp.com",
        "gcs.prod.monitoring.core.windows.net",
        "*.prod.warm.ingest.monitor.core.windows.net",
      ]
      protocols {
        type = "Http"
        port = 80
      }
      protocols {
        type = "Https"
        port = 443
      }
    }
  }
}

# La tabla de rutas obliga a los nodos a salir por el Firewall.
resource "azurerm_route_table" "nodos" {
  name                = "rt-nodos"
  resource_group_name = local.rg
  location            = local.region

  route {
    name                   = "todo-al-firewall"
    address_prefix         = "0.0.0.0/0"
    next_hop_type          = "VirtualAppliance"
    next_hop_in_ip_address = azurerm_firewall.hub.ip_configuration[0].private_ip_address
  }
}

resource "azurerm_subnet_route_table_association" "nodos" {
  subnet_id      = azurerm_subnet.nodos.id
  route_table_id = azurerm_route_table.nodos.id
}

resource "azurerm_public_ip" "bastion" {
  count               = var.con_bastion ? 1 : 0
  name                = "pip-bastion"
  resource_group_name = local.rg
  location            = local.region
  allocation_method   = "Static"
  sku                 = "Standard"
}

resource "azurerm_bastion_host" "hub" {
  count               = var.con_bastion ? 1 : 0
  name                = "bas-hub"
  resource_group_name = local.rg
  location            = local.region
  sku                 = "Standard"
  tunneling_enabled   = true

  ip_configuration {
    name                 = "config"
    subnet_id            = azurerm_subnet.bastion.id
    public_ip_address_id = azurerm_public_ip.bastion[0].id
  }
}
