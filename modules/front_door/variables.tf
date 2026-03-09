variable "resource_group_name" {
  description = "Resource group name"
  type        = string
}

variable "front_door_profile_name" {
  description = "Front Door profile name"
  type        = string
}

variable "front_door_endpoint_name" {
  description = "Front Door endpoint name"
  type        = string
}

variable "front_door_sku" {
  description = "Front Door SKU"
  type        = string
}

variable "origin_group_name" {
  description = "Origin group name"
  type        = string
}

variable "app_service_hostnames" {
  description = "List of App Service hostnames"
  type        = list(string)
}

variable "health_probe_path" {
  description = "Health probe path"
  type        = string
}

variable "health_probe_interval" {
  description = "Health probe interval in seconds"
  type        = number
}

variable "health_probe_method" {
  description = "Health probe HTTP method"
  type        = string
}

variable "origin_weight" {
  description = "Origin weight"
  type        = number
}

variable "origin_priority" {
  description = "Origin priority"
  type        = number
}

variable "sample_size" {
  description = "Load balancing sample size"
  type        = number
}

variable "successful_samples" {
  description = "Required successful samples"
  type        = number
}

variable "latency_sensitivity" {
  description = "Latency sensitivity in ms"
  type        = number
}

variable "custom_domain_fqdn" {
  description = "Custom domain FQDN (e.g. www.contoso.com)"
  type        = string
}

variable "custom_domain_resource_name" {
  description = "Unique resource name for the Front Door custom domain resource (e.g. www-contoso-com-a1b2). Must not contain dots. Uses a random suffix to avoid BadRequest errors on re-deployments."
  type        = string
}

variable "enable_custom_domain" {
  description = "Whether to enable custom domain"
  type        = bool
}

variable "dns_zone_id" {
  description = "Azure DNS Zone ID - required for Front Door to auto-validate the custom domain via Azure DNS"
  type        = string
}

variable "tags" {
  description = "Tags to apply to resources"
  type        = map(string)
}
