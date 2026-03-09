variable "resource_group_name" {
  description = "Resource group name"
  type        = string
}

variable "location" {
  description = "Azure region"
  type        = string
}

variable "tags" {
  description = "Tags to apply to resources"
  type        = map(string)
  default     = {}
}

# ─── Log Analytics ────────────────────────────────────────────
variable "log_analytics_workspace_name" {
  description = "Name for the Log Analytics Workspace"
  type        = string
}

variable "log_retention_days" {
  description = "Number of days to retain logs in Log Analytics"
  type        = number
  default     = 30
}

# ─── Front Door ───────────────────────────────────────────────
variable "front_door_profile_id" {
  description = "Front Door profile resource ID - used for diagnostic settings"
  type        = string
}

variable "front_door_profile_name" {
  description = "Front Door profile name - used for naming diagnostic settings"
  type        = string
}

variable "front_door_sku" {
  description = "Front Door SKU - must match WAF policy SKU (Standard_AzureFrontDoor or Premium_AzureFrontDoor)"
  type        = string
}

variable "front_door_domain_ids" {
  description = "List of Front Door domain resource IDs to associate WAF policy with (endpoint + custom domain)"
  type        = list(string)
}

# ─── WAF Policy ───────────────────────────────────────────────
variable "waf_policy_name" {
  description = "Name for the WAF policy"
  type        = string
}

variable "waf_mode" {
  description = "WAF mode: Detection (log only) or Prevention (actively block). Always start with Detection!"
  type        = string
  default     = "Detection"
  validation {
    condition     = contains(["Detection", "Prevention"], var.waf_mode)
    error_message = "WAF mode must be Detection or Prevention."
  }
}

variable "waf_redirect_url" {
  description = "URL to redirect blocked requests to (optional). Leave null to return 403 response."
  type        = string
  default     = null
}

variable "waf_rate_limit_threshold" {
  description = "Maximum number of requests per minute per IP before rate limit kicks in"
  type        = number
  default     = 100
  validation {
    condition     = var.waf_rate_limit_threshold >= 1 && var.waf_rate_limit_threshold <= 10000
    error_message = "Rate limit threshold must be between 1 and 10000."
  }
}

variable "waf_allowed_countries" {
  description = "List of allowed country codes for geo filtering. Requests from other countries will be blocked. E.g. [\"IN\", \"US\", \"GB\"]"
  type        = list(string)
  default     = ["IN"]
}
