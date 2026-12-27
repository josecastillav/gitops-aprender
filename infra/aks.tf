resource "azurerm_user_assigned_identity" "aks" {
  name                = "id-aks-banco"
  resource_group_name = local.rg
  location            = local.region
}

resource "azurerm_role_assignment" "aks_red" {
  scope                = data.azurerm_resource_group.banco.id
  role_definition_name = "Network Contributor"
  principal_id         = azurerm_user_assigned_identity.aks.principal_id
  principal_type       = "ServicePrincipal"
}

resource "azurerm_log_analytics_workspace" "banco" {
  name                = "log-banco"
  resource_group_name = local.rg
  location            = local.region
  sku                 = "PerGB2018"
  retention_in_days   = 30
  daily_quota_gb      = 1
}

resource "azurerm_kubernetes_cluster" "banco" {
  name                = "aks-banco"
  resource_group_name = local.rg
  location            = local.region
  dns_prefix          = "aks-banco"

  # Entra ID: identidad de las personas. Sin cuentas locales.
  local_account_disabled = true
  azure_active_directory_role_based_access_control {
    azure_rbac_enabled = true
    tenant_id          = data.azurerm_client_config.actual.tenant_id
  }

  # Workload Identity: identidad de cada aplicacion.
  oidc_issuer_enabled       = true
  workload_identity_enabled = true

  # Azure Policy y Defender.
  azure_policy_enabled = true
  microsoft_defender {
    log_analytics_workspace_id = azurerm_log_analytics_workspace.banco.id
  }

  key_vault_secrets_provider {
    secret_rotation_enabled  = true
    secret_rotation_interval = "2m"
  }

  # Solo estas IP pueden hablar con la API de Kubernetes.
  api_server_access_profile {
    authorized_ip_ranges = concat(
      ["${var.mi_ip}/32", "${azurerm_public_ip.firewall.ip_address}/32"],
      [for ip in azurerm_public_ip.bastion : "${ip.ip_address}/32"],
    )
  }

  identity {
    type         = "UserAssigned"
    identity_ids = [azurerm_user_assigned_identity.aks.id]
  }

  default_node_pool {
    name                         = "sistema"
    vm_size                      = "Standard_D2s_v4"
    node_count                   = 1
    vnet_subnet_id               = azurerm_subnet.nodos.id
    only_critical_addons_enabled = true
    temporary_name_for_rotation  = "temporal"

    upgrade_settings {
      max_surge = "1"
    }
  }

  node_provisioning_profile {
    mode = "Manual"
  }

  network_profile {
    network_plugin      = "azure"
    network_plugin_mode = "overlay"
    network_data_plane  = "cilium"
    network_policy      = "cilium"
    outbound_type       = "userDefinedRouting"
    pod_cidr            = "10.244.0.0/16"
    service_cidr        = "10.30.0.0/16"
    dns_service_ip      = "10.30.0.10"
  }

  # Las metricas y los logs los activas con az en el bloque 6.
  lifecycle {
    ignore_changes = [monitor_metrics, oms_agent]
  }

  # Sin ruta, reglas y peering, los nodos no podrian salir y la creacion falla.
  depends_on = [
    azurerm_role_assignment.aks_red,
    azurerm_subnet_route_table_association.nodos,
    azurerm_firewall_policy_rule_collection_group.aks,
    azurerm_virtual_network_peering.hub_a_spoke,
    azurerm_virtual_network_peering.spoke_a_hub,
  ]
}

resource "azurerm_kubernetes_cluster_node_pool" "usuario" {
  name                  = "usuario"
  kubernetes_cluster_id = azurerm_kubernetes_cluster.banco.id
  vm_size               = var.tamano_usuario
  vnet_subnet_id        = azurerm_subnet.nodos.id
  mode                  = "User"
  zones                 = ["1", "2", "3"]
  auto_scaling_enabled  = true
  min_count             = 1
  max_count             = 3

  upgrade_settings {
    max_surge = "10%"
  }

  lifecycle {
    ignore_changes = [node_count]
  }
}

# Tu usuario administra el cluster con Entra ID.
resource "azurerm_role_assignment" "admin" {
  scope                = azurerm_kubernetes_cluster.banco.id
  role_definition_name = "Azure Kubernetes Service RBAC Cluster Admin"
  principal_id         = var.admin_object_id
  principal_type       = "User"
}
