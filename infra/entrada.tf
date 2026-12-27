resource "azurerm_user_assigned_identity" "appgw" {
  name                = "id-appgw"
  resource_group_name = local.rg
  location            = local.region
}

resource "azurerm_role_assignment" "appgw_lee_certificado" {
  scope                = azurerm_key_vault.banco.id
  role_definition_name = "Key Vault Secrets User"
  principal_id         = azurerm_user_assigned_identity.appgw.principal_id
  principal_type       = "ServicePrincipal"
}

resource "azurerm_public_ip" "appgw" {
  name                = "pip-appgw"
  resource_group_name = local.rg
  location            = local.region
  allocation_method   = "Static"
  sku                 = "Standard"
  zones               = ["1", "2", "3"]
}

resource "azurerm_web_application_firewall_policy" "banco" {
  name                = "waf-banco"
  resource_group_name = local.rg
  location            = local.region

  policy_settings {
    enabled = true
    mode    = "Prevention"
  }

  managed_rules {
    managed_rule_set {
      type    = "Microsoft_DefaultRuleSet"
      version = "2.1"
    }
  }
}

resource "azurerm_application_gateway" "banco" {
  name                = "agw-banco"
  resource_group_name = local.rg
  location            = local.region
  zones               = ["1", "2", "3"]
  firewall_policy_id  = azurerm_web_application_firewall_policy.banco.id

  sku {
    name = "WAF_v2"
    tier = "WAF_v2"
  }

  autoscale_configuration {
    min_capacity = 0
    max_capacity = 2
  }

  identity {
    type         = "UserAssigned"
    identity_ids = [azurerm_user_assigned_identity.appgw.id]
  }

  gateway_ip_configuration {
    name      = "subred"
    subnet_id = azurerm_subnet.appgw.id
  }

  # Por donde entra el cliente.
  frontend_ip_configuration {
    name                 = "publica"
    public_ip_address_id = azurerm_public_ip.appgw.id
  }

  frontend_port {
    name = "https"
    port = 443
  }

  ssl_certificate {
    name                = "banco-lab"
    key_vault_secret_id = azurerm_key_vault_certificate.publico.versionless_secret_id
  }

  http_listener {
    name                           = "entrada-https"
    frontend_ip_configuration_name = "publica"
    frontend_port_name             = "https"
    protocol                       = "Https"
    ssl_certificate_name           = "banco-lab"
  }

  # A donde manda el trafico: la IP privada de Gateway API.
  backend_address_pool {
    name         = "gateway-api"
    ip_addresses = ["10.20.1.250"]
  }

  trusted_root_certificate {
    name = "ca-lab"
    data = base64encode(tls_self_signed_cert.ca.cert_pem)
  }

  probe {
    name                = "salud"
    protocol            = "Https"
    host                = "banco.lab"
    path                = "/healthz"
    interval            = 15
    timeout             = 10
    unhealthy_threshold = 3
  }

  backend_http_settings {
    name                           = "https-interno"
    port                           = 443
    protocol                       = "Https"
    cookie_based_affinity          = "Disabled"
    request_timeout                = 20
    host_name                      = "banco.lab"
    probe_name                     = "salud"
    trusted_root_certificate_names = ["ca-lab"]
  }

  # Une la entrada con el destino.
  request_routing_rule {
    name                       = "todo-a-gateway-api"
    priority                   = 100
    rule_type                  = "Basic"
    http_listener_name         = "entrada-https"
    backend_address_pool_name  = "gateway-api"
    backend_http_settings_name = "https-interno"
  }

  depends_on = [azurerm_role_assignment.appgw_lee_certificado]
}

output "ip_publica" {
  value = azurerm_public_ip.appgw.ip_address
}
