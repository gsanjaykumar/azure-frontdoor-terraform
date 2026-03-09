output "waf_policy_id" {
  description = "WAF policy resource ID"
  value       = azurerm_cdn_frontdoor_firewall_policy.waf.id
}

output "waf_policy_name" {
  description = "WAF policy name"
  value       = azurerm_cdn_frontdoor_firewall_policy.waf.name
}

output "waf_mode" {
  description = "Current WAF mode (Detection or Prevention)"
  value       = azurerm_cdn_frontdoor_firewall_policy.waf.mode
}

output "log_analytics_workspace_id" {
  description = "Log Analytics Workspace resource ID"
  value       = azurerm_log_analytics_workspace.law.id
}

output "log_analytics_workspace_name" {
  description = "Log Analytics Workspace name"
  value       = azurerm_log_analytics_workspace.law.name
}

output "log_analytics_queries" {
  description = "Useful Kusto queries for WAF log analysis"
  value = {
    waf_all_events    = "AFDWebApplicationFirewallLog | order by TimeGenerated desc | take 50"
    waf_blocked       = "AFDWebApplicationFirewallLog | where Action == 'Block' | project TimeGenerated, ClientIP, RequestUri, RuleName, Action | order by TimeGenerated desc"
    waf_by_rule       = "AFDWebApplicationFirewallLog | summarize Count = count() by RuleName, Action | order by Count desc"
    access_logs       = "AzureDiagnostics | where ResourceProvider == 'MICROSOFT.CDN' | project TimeGenerated, requestUri_s, httpStatusCode_d, clientIp_s, userAgent_s | order by TimeGenerated desc"
    health_probe_logs = "AzureDiagnostics | where Category == 'FrontDoorHealthProbeLog' | project TimeGenerated, originName_s, httpStatusCode_d, result_s | order by TimeGenerated desc"
  }
}
