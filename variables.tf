# ─── General ────────────────────────────────────────────────
variable "project_name" {
  description = "Project name used for resource naming"
  type        = string
  default     = "frontdoor-demo"
}

variable "environment" {
  description = "Environment name (dev, staging, prod)"
  type        = string
  default     = "dev"
}

variable "location" {
  description = "Azure region for all resources"
  type        = string
  default     = "South India"
}

variable "resource_group_name" {
  description = "Name of the resource group"
  type        = string
  default     = "rg-frontdoor-demo"
}

variable "tags" {
  description = "Tags to apply to all resources"
  type        = map(string)
  default = {
    Project     = "FrontDoor-Demo"
    Environment = "dev"
    ManagedBy   = "Terraform"
  }
}

# ─── App Service ─────────────────────────────────────────────
variable "app_service_plan_sku" {
  description = "SKU for App Service Plan"
  type        = string
  default     = "B1"
  validation {
    condition     = contains(["B1", "B2", "B3", "S1", "S2", "S3", "P1v2", "P2v2", "P3v2"], var.app_service_plan_sku)
    error_message = "SKU must be one of B1, B2, B3, S1, S2, S3, P1v2, P2v2, P3v2."
  }
}

variable "python_version" {
  description = "Python version for App Services"
  type        = string
  default     = "3.12"
  validation {
    condition     = contains(["3.9", "3.10", "3.11", "3.12"], var.python_version)
    error_message = "Python version must be one of 3.9, 3.10, 3.11, 3.12."
  }
}

variable "app_count" {
  description = "Number of App Services to create"
  type        = number
  default     = 2
  validation {
    condition     = var.app_count >= 1 && var.app_count <= 5
    error_message = "App count must be between 1 and 5."
  }
}

# ─── Front Door ──────────────────────────────────────────────
variable "front_door_sku" {
  description = "SKU for Azure Front Door"
  type        = string
  default     = "Standard_AzureFrontDoor"
  validation {
    condition     = contains(["Standard_AzureFrontDoor", "Premium_AzureFrontDoor"], var.front_door_sku)
    error_message = "Front Door SKU must be Standard_AzureFrontDoor or Premium_AzureFrontDoor."
  }
}

variable "health_probe_path" {
  description = "Path for health probe endpoint"
  type        = string
  default     = "/health"
}

variable "health_probe_interval" {
  description = "Health probe interval in seconds"
  type        = number
  default     = 60
  validation {
    condition     = contains([30, 60, 120, 255], var.health_probe_interval)
    error_message = "Health probe interval must be 30, 60, 120, or 255 seconds."
  }
}

variable "health_probe_method" {
  description = "Health probe HTTP method"
  type        = string
  default     = "GET"
  validation {
    condition     = contains(["GET", "HEAD"], var.health_probe_method)
    error_message = "Health probe method must be GET or HEAD."
  }
}

# ─── Load Balancing ──────────────────────────────────────────
variable "origin_weight" {
  description = "Weight for each origin (load balancing)"
  type        = number
  default     = 50
}

variable "origin_priority" {
  description = "Priority for each origin"
  type        = number
  default     = 1
}

variable "sample_size" {
  description = "Number of samples for health evaluation"
  type        = number
  default     = 4
}

variable "successful_samples" {
  description = "Number of successful samples required"
  type        = number
  default     = 3
}

variable "latency_sensitivity" {
  description = "Latency sensitivity in milliseconds"
  type        = number
  default     = 50
}

# ─── Service Principal ───────────────────────────────────────
variable "frontdoor_sp_app_id" {
  description = "Application (client) ID of the Azure Front Door service principal. Used to grant DNS Zone Contributor so Front Door can auto-validate custom domains. Find it at: Azure AD → Enterprise Applications → search 'Microsoft.Azure.Cdn' or 'Azure Front Door'"
  type        = string
  default     = "ad0e1c7e-6d38-4ba4-9efd-0bc77ba9f037"
}

# ─── Custom Domain & DNS ─────────────────────────────────────
variable "domain_name" {
  description = "Root domain name (e.g. contoso.com)"
  type        = string
}

variable "subdomain" {
  description = "Subdomain prefix (e.g. www, app, demo)"
  type        = string
  default     = "www"
}

variable "enable_custom_domain" {
  description = "Whether to configure custom domain and DNS"
  type        = bool
  default     = true
}

# ─── WAF ──────────────────────────────────────────────────────
variable "enable_waf" {
  description = "Whether to create and attach a WAF policy to Front Door"
  type        = bool
  default     = true
}

variable "waf_mode" {
  description = "WAF mode: Detection (log only, safe for testing) or Prevention (actively blocks)"
  type        = string
  default     = "Detection"
  validation {
    condition     = contains(["Detection", "Prevention"], var.waf_mode)
    error_message = "WAF mode must be Detection or Prevention."
  }
}

variable "waf_rate_limit_threshold" {
  description = "Max requests per minute per IP before rate limiting kicks in"
  type        = number
  default     = 100
}

variable "waf_allowed_countries" {
  description = "List of allowed country codes for geo filtering (e.g. [\"IN\", \"US\"]). All others are blocked."
  type        = list(string)
  default     = ["IN"]
}

variable "log_retention_days" {
  description = "Number of days to retain logs in Log Analytics Workspace"
  type        = number
  default     = 30
}
