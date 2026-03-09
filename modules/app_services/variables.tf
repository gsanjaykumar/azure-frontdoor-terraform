variable "resource_group_name" {
  description = "Resource group name"
  type        = string
}

variable "location" {
  description = "Azure region"
  type        = string
}

variable "app_service_plan_name" {
  description = "App Service Plan name"
  type        = string
}

variable "app_service_names" {
  description = "List of App Service names"
  type        = list(string)
}

variable "app_service_plan_sku" {
  description = "App Service Plan SKU"
  type        = string
}

variable "python_version" {
  description = "Python version"
  type        = string
}

variable "app_settings_base" {
  description = "Base app settings for all App Services"
  type        = map(string)
}

variable "startup_command" {
  description = "Startup command for the app"
  type        = string
  default     = "gunicorn --bind=0.0.0.0:8000 app:app"
}

variable "app_zip_path" {
  description = "Path to the zipped Flask application"
  type        = string
}

variable "tags" {
  description = "Tags to apply to resources"
  type        = map(string)
}
