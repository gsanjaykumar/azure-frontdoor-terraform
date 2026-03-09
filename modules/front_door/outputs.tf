output "front_door_id" {
  description = "Front Door Profile ID"
  value       = azurerm_cdn_frontdoor_profile.profile.id
}

output "front_door_endpoint_hostname" {
  description = "Front Door Endpoint hostname"
  value       = azurerm_cdn_frontdoor_endpoint.endpoint.host_name
}

output "front_door_endpoint_url" {
  description = "Front Door Endpoint URL"
  value       = "https://${azurerm_cdn_frontdoor_endpoint.endpoint.host_name}"
}

output "origin_group_id" {
  description = "Origin Group ID"
  value       = azurerm_cdn_frontdoor_origin_group.og.id
}

output "custom_domain_validation_token" {
  description = "Custom domain validation token for DNS TXT record"
  value = var.enable_custom_domain ? (
    azurerm_cdn_frontdoor_custom_domain.domain[0].validation_token
  ) : null
}

output "custom_domain_url" {
  description = "Custom Domain URL"
  value       = var.enable_custom_domain ? "https://${var.custom_domain_fqdn}" : null
}

output "front_door_profile_name" {
  description = "Front Door Profile name"
  value       = azurerm_cdn_frontdoor_profile.profile.name
}

# ─── WAF Association IDs ──────────────────────────────────────
# WAF policy must be associated to domain IDs (not hostnames).
# Provides both endpoint + custom domain IDs for WAF association.
output "front_door_endpoint_id" {
  description = "Front Door endpoint resource ID - used for WAF association"
  value       = azurerm_cdn_frontdoor_endpoint.endpoint.id
}

output "front_door_custom_domain_id" {
  description = "Front Door custom domain resource ID - used for WAF association"
  value       = var.enable_custom_domain ? azurerm_cdn_frontdoor_custom_domain.domain[0].id : null
}

output "front_door_domain_ids" {
  description = "All domain IDs to associate WAF with (endpoint + custom domain)"
  value = var.enable_custom_domain ? [
    azurerm_cdn_frontdoor_endpoint.endpoint.id,
    azurerm_cdn_frontdoor_custom_domain.domain[0].id
  ] : [azurerm_cdn_frontdoor_endpoint.endpoint.id]
}
