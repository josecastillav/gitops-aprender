# Certificado 1: del cliente al App Gateway. Lo genera y lo guarda Key Vault.
resource "azurerm_key_vault_certificate" "publico" {
  name         = "banco-lab"
  key_vault_id = azurerm_key_vault.banco.id

  certificate_policy {
    issuer_parameters {
      name = "Self"
    }
    key_properties {
      exportable = true
      key_type   = "RSA"
      key_size   = 2048
      reuse_key  = false
    }
    secret_properties {
      content_type = "application/x-pkcs12"
    }
    x509_certificate_properties {
      subject            = "CN=banco.lab"
      validity_in_months = 3
      key_usage          = ["digitalSignature", "keyEncipherment"]

      subject_alternative_names {
        dns_names = ["banco.lab"]
      }
    }
  }

  depends_on = [azurerm_role_assignment.admin_kv]
}

# Certificado 2: del App Gateway al cluster. Lo firma una CA de laboratorio.
resource "tls_private_key" "ca" {
  algorithm = "RSA"
  rsa_bits  = 2048
}

resource "tls_self_signed_cert" "ca" {
  private_key_pem       = tls_private_key.ca.private_key_pem
  is_ca_certificate     = true
  validity_period_hours = 720
  allowed_uses          = ["cert_signing", "crl_signing", "digital_signature"]

  subject {
    common_name = "CA del laboratorio"
  }
}

resource "tls_private_key" "interno" {
  algorithm = "RSA"
  rsa_bits  = 2048
}

resource "tls_cert_request" "interno" {
  private_key_pem = tls_private_key.interno.private_key_pem
  dns_names       = ["banco.lab"]

  subject {
    common_name = "banco.lab"
  }
}

resource "tls_locally_signed_cert" "interno" {
  cert_request_pem      = tls_cert_request.interno.cert_request_pem
  ca_private_key_pem    = tls_private_key.ca.private_key_pem
  ca_cert_pem           = tls_self_signed_cert.ca.cert_pem
  validity_period_hours = 720
  allowed_uses          = ["digital_signature", "key_encipherment", "server_auth"]
}

output "interno_cert" {
  value = tls_locally_signed_cert.interno.cert_pem
}

output "interno_llave" {
  value     = tls_private_key.interno.private_key_pem
  sensitive = true
}
