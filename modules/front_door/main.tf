# ─── Front Door Profile ──────────────────────────────────────
resource "azurerm_cdn_frontdoor_profile" "profile" {
  name                = var.front_door_profile_name
  resource_group_name = var.resource_group_name
  sku_name            = var.front_door_sku
  tags                = var.tags
}

# ─── Front Door Endpoint ─────────────────────────────────────
resource "azurerm_cdn_frontdoor_endpoint" "endpoint" {
  name                     = var.front_door_endpoint_name
  cdn_frontdoor_profile_id = azurerm_cdn_frontdoor_profile.profile.id
  tags                     = var.tags
}

# ─── Origin Group ────────────────────────────────────────────
resource "azurerm_cdn_frontdoor_origin_group" "og" {
  name                     = var.origin_group_name
  cdn_frontdoor_profile_id = azurerm_cdn_frontdoor_profile.profile.id

  load_balancing {
    sample_size                        = var.sample_size
    successful_samples_required        = var.successful_samples
    additional_latency_in_milliseconds = var.latency_sensitivity
  }

  health_probe {
    path                = var.health_probe_path
    protocol            = "Https"
    request_type        = var.health_probe_method
    interval_in_seconds = var.health_probe_interval
  }

  session_affinity_enabled = false
}

# ─── Origins (Dynamic) ───────────────────────────────────────
resource "azurerm_cdn_frontdoor_origin" "origins" {
  count                         = length(var.app_service_hostnames)
  name                          = "origin-${count.index + 1}"
  cdn_frontdoor_origin_group_id = azurerm_cdn_frontdoor_origin_group.og.id

  enabled                        = true
  host_name                      = var.app_service_hostnames[count.index]
  http_port                      = 80
  https_port                     = 443
  origin_host_header             = var.app_service_hostnames[count.index]
  priority                       = var.origin_priority
  weight                         = var.origin_weight
  certificate_name_check_enabled = true
}

# ─── Custom Domain ───────────────────────────────────────────
# LESSON LEARNED: Azure Front Door API rejects the resource name if it looks
# like a plain FQDN-converted string (e.g. "www-contoso-com").
# It appends an internal random suffix to domain resource keys (e.g. "www-contoso-com-2d57"),
# and if you try to recreate with the same base name you get:
#   BadRequest: "Property 'AfdDomainEntityKey.AfdDomainName' cannot be set to 'www.contoso.com'"
#
# Fix: always include a random suffix in the resource name (passed from locals.tf).
# e.g. custom_domain_resource_name = "www-contoso-com-a1b2"
resource "azurerm_cdn_frontdoor_custom_domain" "domain" {
  count                    = var.enable_custom_domain ? 1 : 0
  name                     = var.custom_domain_resource_name
  cdn_frontdoor_profile_id = azurerm_cdn_frontdoor_profile.profile.id
  dns_zone_id              = var.dns_zone_id
  host_name                = var.custom_domain_fqdn

  tls {
    certificate_type    = "ManagedCertificate"
    minimum_tls_version = "TLS12"
  }
}

# ─── Route ───────────────────────────────────────────────────
resource "azurerm_cdn_frontdoor_route" "route" {
  name                          = "default-route"
  cdn_frontdoor_endpoint_id     = azurerm_cdn_frontdoor_endpoint.endpoint.id
  cdn_frontdoor_origin_group_id = azurerm_cdn_frontdoor_origin_group.og.id
  cdn_frontdoor_origin_ids      = azurerm_cdn_frontdoor_origin.origins[*].id

  cdn_frontdoor_custom_domain_ids = var.enable_custom_domain ? [
    azurerm_cdn_frontdoor_custom_domain.domain[0].id
  ] : []

  enabled                = true
  forwarding_protocol    = "HttpsOnly"
  https_redirect_enabled = true
  patterns_to_match      = ["/*"]
  supported_protocols    = ["Http", "Https"]
  link_to_default_domain = true

  depends_on = [
    azurerm_cdn_frontdoor_origin.origins,
    azurerm_cdn_frontdoor_custom_domain.domain
  ]
}

# ─── Security Headers Rule Set ───────────────────────────────
resource "azurerm_cdn_frontdoor_rule_set" "security" {
  name                     = "SecurityHeaders"
  cdn_frontdoor_profile_id = azurerm_cdn_frontdoor_profile.profile.id
}

resource "azurerm_cdn_frontdoor_rule" "security_headers" {
  name                      = "AddSecurityHeaders"
  cdn_frontdoor_rule_set_id = azurerm_cdn_frontdoor_rule_set.security.id
  order                     = 1
  behavior_on_match         = "Continue"

  actions {
    response_header_action {
      header_action = "Overwrite"
      header_name   = "Strict-Transport-Security"
      value         = "max-age=31536000; includeSubDomains"
    }
    response_header_action {
      header_action = "Overwrite"
      header_name   = "X-Content-Type-Options"
      value         = "nosniff"
    }
    response_header_action {
      header_action = "Overwrite"
      header_name   = "X-Frame-Options"
      value         = "SAMEORIGIN"
    }
    response_header_action {
      header_action = "Overwrite"
      header_name   = "X-XSS-Protection"
      value         = "1; mode=block"
    }
  }
}
