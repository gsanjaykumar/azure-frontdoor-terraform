# ─── Log Analytics Workspace ─────────────────────────────────
# Captures all Front Door logs including WAF events, access logs,
# and health probe logs. Required for WAF log queries.
resource "azurerm_log_analytics_workspace" "law" {
  name                = var.log_analytics_workspace_name
  location            = var.location
  resource_group_name = var.resource_group_name
  sku                 = "PerGB2018"
  retention_in_days   = var.log_retention_days
  tags                = var.tags
}

# ─── Diagnostic Settings on Front Door ───────────────────────
# Routes Front Door logs to the Log Analytics Workspace.
# Without this, WAF logs won't appear even if WAF policy is active.
#
# Three log categories:
#   FrontDoorWebApplicationFirewallLog → WAF block/detect events
#   FrontDoorAccessLog                 → all requests through Front Door
#   FrontDoorHealthProbeLog            → health probe results per origin
resource "azurerm_monitor_diagnostic_setting" "frontdoor" {
  name                       = "${var.front_door_profile_name}-diag"
  target_resource_id         = var.front_door_profile_id
  log_analytics_workspace_id = azurerm_log_analytics_workspace.law.id

  enabled_log {
    category = "FrontDoorWebApplicationFirewallLog"
  }

  enabled_log {
    category = "FrontDoorAccessLog"
  }

  enabled_log {
    category = "FrontDoorHealthProbeLog"
  }

  metric {
    category = "AllMetrics"
    enabled  = true
  }
}

# ─── WAF Policy ───────────────────────────────────────────────
# Web Application Firewall policy for Azure Front Door Standard/Premium.
# Standard SKU supports custom rules only (no managed/OWASP rule sets).
# Premium SKU adds Microsoft managed rules + bot protection.
#
# LESSON LEARNED: Always start in Detection mode!
# Detection → logs matches but never blocks → safe for testing
# Prevention → actively blocks matching requests → production mode
# Switch to Prevention only after reviewing Detection logs.
resource "azurerm_cdn_frontdoor_firewall_policy" "waf" {
  name                              = var.waf_policy_name
  resource_group_name               = var.resource_group_name
  sku_name                          = var.front_door_sku
  enabled                           = true
  mode                              = var.waf_mode
  redirect_url                      = var.waf_redirect_url
  custom_block_response_status_code = 403
  custom_block_response_body        = base64encode("<html><body><h1>403 - Access Denied</h1><p>Your request has been blocked by the Web Application Firewall.</p></body></html>")
  tags                              = var.tags

  # ── Custom Rule 1: Rate Limiting ────────────────────────────
  # Blocks IPs that exceed threshold requests per minute.
  # Protects against DoS attacks and aggressive crawlers.
  # LESSON LEARNED: Set threshold high enough to avoid blocking
  # legitimate users - 100 req/min is a good starting point.
  custom_rule {
    name                           = "RateLimitRule"
    enabled                        = true
    priority                       = 1
    rate_limit_duration_in_minutes = 1
    rate_limit_threshold           = var.waf_rate_limit_threshold
    type                           = "RateLimitRule"
    action                         = "Block"

    match_condition {
      match_variable     = "RequestUri"
      operator           = "BeginsWith"
      negation_condition = false
      match_values       = ["/"]
    }
  }

  # ── Custom Rule 2: Block Bad Bots ───────────────────────────
  # Blocks known malicious scanning tools by User-Agent string.
  # sqlmap  → SQL injection scanner
  # nikto   → web vulnerability scanner
  # nmap    → network/port scanner
  # masscan → high-speed port scanner
  custom_rule {
    name     = "BlockBadBots"
    enabled  = true
    priority = 2
    type     = "MatchRule"
    action   = "Block"

    match_condition {
      match_variable     = "RequestHeader"
      selector           = "User-Agent"
      operator           = "Contains"
      negation_condition = false
      match_values       = ["sqlmap", "nikto", "nmap", "masscan"]
      transforms         = ["Lowercase"]
    }
  }

  # ── Custom Rule 3: Geo Filtering ────────────────────────────
  # Blocks requests from countries outside the allowed list.
  # Adjust var.waf_allowed_countries to match your user base.
  # Default: IN (India) only
  # Add more: ["IN", "US", "GB", "AU"] etc.
  custom_rule {
    name     = "GeoFilterRule"
    enabled  = true
    priority = 3
    type     = "MatchRule"
    action   = "Block"

    match_condition {
      match_variable     = "RemoteAddr"
      operator           = "GeoMatch"
      negation_condition = true
      match_values       = var.waf_allowed_countries
    }
  }
}

# ─── WAF Policy Association to Front Door ────────────────────
# Links the WAF policy to specific domains on the Front Door profile.
# WAF does nothing until associated - this is a common gotcha!
# Associates to both:
#   - The *.azurefd.net default endpoint
#   - The custom domain (www.yourdomain.com)
resource "azurerm_cdn_frontdoor_security_policy" "waf_association" {
  name                     = "${var.waf_policy_name}secpolicy"
  cdn_frontdoor_profile_id = var.front_door_profile_id

  security_policies {
    firewall {
      cdn_frontdoor_firewall_policy_id = azurerm_cdn_frontdoor_firewall_policy.waf.id

      association {
        patterns_to_match = ["/*"]

        # Associate to all provided domain IDs
        # (Front Door endpoint + custom domain)
        dynamic "domain" {
          for_each = var.front_door_domain_ids
          content {
            cdn_frontdoor_domain_id = domain.value
          }
        }
      }
    }
  }
}
