locals {
  # ─── Naming Convention ──────────────────────────────────────
  name_prefix = "${var.project_name}-${var.environment}"
  suffix      = random_string.suffix.result

  # Resource Names
  resource_group_name      = var.resource_group_name
  app_service_plan_name    = "${local.name_prefix}-plan-${local.suffix}"
  front_door_profile_name  = "${local.name_prefix}-afd-${local.suffix}"
  front_door_endpoint_name = "${local.name_prefix}-endpoint-${local.suffix}"
  origin_group_name        = "${local.name_prefix}-og-${local.suffix}"
  dns_zone_name            = var.domain_name

  # App Service names - generates list based on app_count
  app_service_names = [
    for i in range(1, var.app_count + 1) :
    "${local.name_prefix}-webapp-${i}-${local.suffix}"
  ]

  # Custom Domain FQDN
  custom_domain_fqdn = "${var.subdomain}.${var.domain_name}"

  # Custom Domain resource name for Front Door
  # Azure Front Door API requires a unique resource name for the custom domain resource.
  # Using a random suffix avoids "AfdDomainName already exists" conflicts on re-deployments.
  # e.g. www-contoso-com-a1b2c3
  custom_domain_resource_name = "${replace(local.custom_domain_fqdn, ".", "-")}-${random_string.domain_suffix.result}"

  # ─── Common Tags ────────────────────────────────────────────
  common_tags = merge(var.tags, {
    Environment = var.environment
    Project     = var.project_name
    ManagedBy   = "Terraform"
  })

  # ─── App Service Config ─────────────────────────────────────
  app_settings_base = {
    "WEBSITES_ENABLE_APP_SERVICE_STORAGE" = "false"
    "SCM_DO_BUILD_DURING_DEPLOYMENT"      = "true"
    "PYTHON_ENABLE_GUNICORN_MULTIWORKERS" = "true"
  }

  # ─── WAF & Monitoring Names ──────────────────────────────────
  # WAF policy name must be alphanumeric only - NO hyphens allowed!
  # Azure rejects WAF policy names with hyphens silently (policy creates
  # but WAF events never log to AFDWebApplicationFirewallLog table)
  waf_policy_name              = "${replace(local.name_prefix, "-", "")}waf${local.suffix}"
  log_analytics_workspace_name = "${local.name_prefix}-law-${local.suffix}"
}

# Random suffix for unique resource naming
resource "random_string" "suffix" {
  length  = 6
  special = false
  upper   = false
}

# Separate short suffix for the custom domain resource name in Front Door.
# Kept separate so destroying & re-creating the domain resource gets a fresh name,
# avoiding the Azure API "AfdDomainName cannot be set" BadRequest error.
resource "random_string" "domain_suffix" {
  length  = 4
  special = false
  upper   = false
}
