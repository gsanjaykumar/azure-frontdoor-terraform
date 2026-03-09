# ─── Resource Group ───────────────────────────────────────────
resource "azurerm_resource_group" "rg" {
  name     = local.resource_group_name
  location = var.location
  tags     = local.common_tags
}

# ─── Archive Flask App ────────────────────────────────────────
data "archive_file" "app_zip" {
  type        = "zip"
  source_dir  = "${path.module}/app"
  output_path = "${path.module}/.terraform/app.zip"
}

# ─────────────────────────────────────────────────────────────
# CIRCULAR DEPENDENCY FIX
# ─────────────────────────────────────────────────────────────
# OLD (broken):  dns ──> front_door (needs dns_zone_id)
#                front_door ──> dns (needs validation_token)   CYCLE!
#
# Fix: split dns into two independent modules:
#   1. dns_zone    → creates DNS Zone only (no Front Door dependency)
#                    outputs: dns_zone_id, dns_zone_name, name_servers
#   2. front_door  → uses dns_zone_id to create custom domain resource
#                    outputs: validation_token, endpoint_hostname
#   3. dns_records → uses validation_token to create TXT + CNAME records
#
# Clean dependency graph (no cycles):
#   dns_zone → front_door → dns_records
# ─────────────────────────────────────────────────────────────

# ─── STEP 1: DNS Zone (no dependencies on other modules) ─────
module "dns_zone" {
  source = "./modules/dns_zone"

  resource_group_name = azurerm_resource_group.rg.name
  domain_name         = var.domain_name
  tags                = local.common_tags

  depends_on = [azurerm_resource_group.rg]
}

# ─── STEP 2: App Services ─────────────────────────────────────
module "app_services" {
  source = "./modules/app_services"

  resource_group_name   = azurerm_resource_group.rg.name
  location              = var.location
  app_service_plan_name = local.app_service_plan_name
  app_service_names     = local.app_service_names
  app_service_plan_sku  = var.app_service_plan_sku
  python_version        = var.python_version
  app_settings_base     = local.app_settings_base
  startup_command       = "gunicorn --bind=0.0.0.0:8000 app:app"
  app_zip_path          = data.archive_file.app_zip.output_path
  tags                  = local.common_tags

  depends_on = [azurerm_resource_group.rg]
}

# ─── STEP 3: Grant Front Door SP DNS Zone Contributor access ──
# WHY THIS IS NEEDED:
#   Azure Front Door validates custom domain ownership by checking a TXT record.
#   When you select "Azure Managed DNS", Front Door needs permission to read/write
#   records in your DNS Zone. Without this role, auto-validation silently fails.
#
# LESSON LEARNED from portal experience:
#   - "Azure Managed DNS" does NOT fully auto-create records via the UI
#   - Even with role assigned, portal sometimes shows "DNS records not created"
#   - Root cause: Azure Front Door portal/API limitation - auto-creation is unreliable
#   - Reliable fix: Terraform explicitly creates the TXT and CNAME records (dns_records module)
#   - The role assignment is still needed for Front Door to verify the records
#
# HOW TO FIND THE APP ID (frontdoor_sp_app_id in variables.tf):
#   Portal: Azure AD → Enterprise Applications → search "Microsoft.Azure.Cdn"
#   CLI:    az ad sp list --display-name "Microsoft.Azure.Cdn" --query "[].{appId:appId,name:displayName}"
#   If not found: az ad sp create --id ad0e1c7e-6d38-4ba4-9efd-0bc77ba9f037

data "azuread_service_principal" "frontdoor" {
  count     = var.enable_custom_domain ? 1 : 0
  client_id = var.frontdoor_sp_app_id
}

resource "azurerm_role_assignment" "frontdoor_dns_contributor" {
  count                = var.enable_custom_domain ? 1 : 0
  scope                = module.dns_zone.dns_zone_id
  role_definition_name = "DNS Zone Contributor"
  principal_id         = data.azuread_service_principal.frontdoor[0].object_id

  depends_on = [module.dns_zone]
}

# ─── STEP 4: Front Door (depends on DNS Zone ID + role assignment) ─
module "front_door" {
  source = "./modules/front_door"

  resource_group_name         = azurerm_resource_group.rg.name
  front_door_profile_name     = local.front_door_profile_name
  front_door_endpoint_name    = local.front_door_endpoint_name
  front_door_sku              = var.front_door_sku
  origin_group_name           = local.origin_group_name
  app_service_hostnames       = module.app_services.app_service_hostnames
  health_probe_path           = var.health_probe_path
  health_probe_interval       = var.health_probe_interval
  health_probe_method         = var.health_probe_method
  origin_weight               = var.origin_weight
  origin_priority             = var.origin_priority
  sample_size                 = var.sample_size
  successful_samples          = var.successful_samples
  latency_sensitivity         = var.latency_sensitivity
  custom_domain_fqdn          = local.custom_domain_fqdn
  custom_domain_resource_name = local.custom_domain_resource_name
  enable_custom_domain        = var.enable_custom_domain
  dns_zone_id                 = module.dns_zone.dns_zone_id
  tags                        = local.common_tags

  depends_on = [
    module.app_services,
    module.dns_zone,
    azurerm_role_assignment.frontdoor_dns_contributor
  ]
}

# ─── STEP 5: DNS Records (depends on Front Door validation token) ─
# LESSON LEARNED: "Azure Managed DNS" auto-creation in portal is unreliable.
# Terraform explicitly creates both records here, which is 100% reliable:
#   _dnsauth.<subdomain>  TXT   <validation_token>   ← domain ownership proof
#   <subdomain>           CNAME <frontdoor-endpoint>  ← traffic routing
#
# These records are created AFTER Front Door custom domain resource exists,
# because the validation_token is only known at that point.
module "dns_records" {
  source = "./modules/dns_records"

  resource_group_name            = azurerm_resource_group.rg.name
  dns_zone_name                  = module.dns_zone.dns_zone_name
  subdomain                      = var.subdomain
  front_door_endpoint_hostname   = module.front_door.front_door_endpoint_hostname
  custom_domain_validation_token = module.front_door.custom_domain_validation_token
  enable_custom_domain           = var.enable_custom_domain

  depends_on = [
    module.dns_zone,
    module.front_door
  ]
}

# ─── STEP 6: WAF Policy + Log Analytics + Diagnostic Settings ─
# Creates WAF policy with 3 custom rules:
#   1. Rate Limiting   → blocks IPs exceeding threshold req/min
#   2. Block Bad Bots  → blocks known malicious scanners by User-Agent
#   3. Geo Filtering   → blocks requests from non-allowed countries
#
# Also creates:
#   - Log Analytics Workspace → captures all Front Door logs
#   - Diagnostic Settings     → routes Front Door logs to workspace
#
# WAF starts in Detection mode (logs but doesn't block).
# Switch to Prevention in terraform.tfvars once logs look good.
module "waf" {
  count  = var.enable_waf ? 1 : 0
  source = "./modules/waf"

  resource_group_name          = azurerm_resource_group.rg.name
  location                     = var.location
  log_analytics_workspace_name = local.log_analytics_workspace_name
  log_retention_days           = var.log_retention_days
  front_door_profile_id        = module.front_door.front_door_id
  front_door_profile_name      = local.front_door_profile_name
  front_door_sku               = var.front_door_sku
  front_door_domain_ids        = module.front_door.front_door_domain_ids
  waf_policy_name              = local.waf_policy_name
  waf_mode                     = var.waf_mode
  waf_rate_limit_threshold     = var.waf_rate_limit_threshold
  waf_allowed_countries        = var.waf_allowed_countries
  tags                         = local.common_tags

  depends_on = [module.front_door]
}
