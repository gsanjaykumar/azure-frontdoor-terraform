# ─── Resource Group ──────────────────────────────────────────
output "resource_group_name" {
  description = "Resource Group name"
  value       = azurerm_resource_group.rg.name
}

# ─── App Services ─────────────────────────────────────────────
output "app_service_urls" {
  description = "Direct App Service URLs (bypass Front Door)"
  value       = module.app_services.app_service_urls
}

output "app_service_names" {
  description = "App Service names"
  value       = module.app_services.app_service_names
}

# ─── Front Door ───────────────────────────────────────────────
output "front_door_endpoint_url" {
  description = "Front Door Endpoint URL (*.azurefd.net)"
  value       = module.front_door.front_door_endpoint_url
}

output "front_door_profile_name" {
  description = "Front Door Profile name"
  value       = module.front_door.front_door_profile_name
}

# ─── Custom Domain ────────────────────────────────────────────
output "custom_domain_url" {
  description = "Custom Domain URL (once DNS + SSL are validated)"
  value       = module.front_door.custom_domain_url
}

# ─── Custom Domain Validation Token ──────────────────────────
# This token is placed in the _dnsauth.<subdomain> TXT record by
# the dns_records module. Shown here for reference / troubleshooting.
output "custom_domain_validation_token" {
  description = "Front Door domain validation token (placed in _dnsauth TXT record)"
  value       = module.front_door.custom_domain_validation_token
}

# ─── DNS ──────────────────────────────────────────────────────
output "dns_name_servers" {
  description = "Azure DNS Zone name servers - update these at your domain registrar (GoDaddy etc.)"
  value       = module.dns_zone.dns_zone_name_servers
}

# ─── DNS Records Created ──────────────────────────────────────
# Summary of the DNS records Terraform created in your Azure DNS Zone.
# After Terraform apply, verify these are visible in the portal / nslookup.
output "dns_records_created" {
  description = "DNS records created in the Azure DNS Zone for Front Door custom domain"
  value = var.enable_custom_domain ? {
    txt_record  = "_dnsauth.${var.subdomain}.${var.domain_name}  →  ${module.front_door.custom_domain_validation_token}"
    cname_record = "${var.subdomain}.${var.domain_name}  →  ${module.front_door.front_door_endpoint_hostname}"
  } : null
}

# ─── WAF ──────────────────────────────────────────────────────
output "waf_policy_name" {
  description = "WAF policy name"
  value       = var.enable_waf ? module.waf[0].waf_policy_name : "WAF disabled"
}

output "waf_mode" {
  description = "Current WAF mode (Detection or Prevention)"
  value       = var.enable_waf ? module.waf[0].waf_mode : "WAF disabled"
}

output "log_analytics_workspace_name" {
  description = "Log Analytics Workspace name"
  value       = var.enable_waf ? module.waf[0].log_analytics_workspace_name : "WAF disabled"
}

output "waf_log_queries" {
  description = "Kusto queries to run in Log Analytics for WAF analysis"
  value       = var.enable_waf ? module.waf[0].log_analytics_queries : null
}

# ─── Test Commands ────────────────────────────────────────────
output "test_commands" {
  description = "Commands to test the deployment"
  value = {
    front_door_health    = "Invoke-WebRequest -Uri '${module.front_door.front_door_endpoint_url}/health' -UseBasicParsing"
    custom_domain        = var.enable_custom_domain ? "Invoke-WebRequest -Uri '${module.front_door.custom_domain_url}/health' -UseBasicParsing" : "Custom domain disabled"
    waf_test_bad_bot     = var.enable_waf ? "Invoke-WebRequest -Uri '${module.front_door.front_door_endpoint_url}/' -Headers @{'User-Agent'='sqlmap/1.0'} -UseBasicParsing" : "WAF disabled"
    waf_test_rate_limit  = var.enable_waf ? "1..110 | ForEach-Object { Invoke-WebRequest -Uri '${module.front_door.front_door_endpoint_url}/health' -UseBasicParsing }" : "WAF disabled"
    nslookup_cname       = var.enable_custom_domain ? "nslookup ${var.subdomain}.${var.domain_name}" : "Custom domain disabled"
    nslookup_txt         = var.enable_custom_domain ? "nslookup -type=TXT _dnsauth.${var.subdomain}.${var.domain_name}" : "Custom domain disabled"
  }
}

# ─── Deployment Summary ───────────────────────────────────────
output "deployment_summary" {
  description = "Complete deployment summary"
  value = <<-EOT

  ╔══════════════════════════════════════════════════════════════╗
  ║           AZURE FRONT DOOR DEPLOYMENT SUMMARY               ║
  ╠══════════════════════════════════════════════════════════════╣
  ║  Resource Group : ${azurerm_resource_group.rg.name}
  ║  Location       : ${var.location}
  ║  Environment    : ${var.environment}
  ╠══════════════════════════════════════════════════════════════╣
  ║  APP SERVICES                                               ║
  ║  App Service 1  : ${module.app_services.app_service_urls[0]}
  ║  App Service 2  : ${module.app_services.app_service_urls[1]}
  ╠══════════════════════════════════════════════════════════════╣
  ║  FRONT DOOR                                                 ║
  ║  Endpoint URL   : ${module.front_door.front_door_endpoint_url}
  ║  Custom Domain  : ${var.enable_custom_domain ? module.front_door.custom_domain_url : "Not configured"}
  ╠══════════════════════════════════════════════════════════════╣
  ║  WAF                                                        ║
  ║  Policy Name    : ${var.enable_waf ? local.waf_policy_name : "Not configured"}
  ║  Mode           : ${var.enable_waf ? var.waf_mode : "Not configured"}
  ║  Log Analytics  : ${var.enable_waf ? local.log_analytics_workspace_name : "Not configured"}
  ╠══════════════════════════════════════════════════════════════╣
  ║  DNS ZONE NAMESERVERS (Update at your domain registrar)     ║
  ║  ${join("\n  ║  ", module.dns_zone.dns_zone_name_servers)}
  ╠══════════════════════════════════════════════════════════════╣
  ║  DNS RECORDS CREATED BY TERRAFORM                           ║
  ║  TXT  : _dnsauth.${var.subdomain}.${var.domain_name}
  ║  CNAME: ${var.subdomain}.${var.domain_name}
  ╚══════════════════════════════════════════════════════════════╝

  EOT
}
