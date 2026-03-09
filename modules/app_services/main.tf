# ─── App Service Plan ────────────────────────────────────────
resource "azurerm_service_plan" "plan" {
  name                = var.app_service_plan_name
  resource_group_name = var.resource_group_name
  location            = var.location
  os_type             = "Linux"
  sku_name            = var.app_service_plan_sku
  tags                = var.tags
}

# ─── App Services (Dynamic count) ───────────────────────────
resource "azurerm_linux_web_app" "apps" {
  count               = length(var.app_service_names)
  name                = var.app_service_names[count.index]
  resource_group_name = var.resource_group_name
  location            = var.location
  service_plan_id     = azurerm_service_plan.plan.id
  tags                = var.tags

  site_config {
    always_on = true

    application_stack {
      python_version = var.python_version
    }

    app_command_line = var.startup_command

    health_check_path                 = "/health"
    health_check_eviction_time_in_min = 10

    cors {
      allowed_origins = ["*"]
    }
  }

  app_settings = merge(var.app_settings_base, {
    "APP_SERVICE_NAME" = var.app_service_names[count.index]
    "REGION"           = var.location
    "INSTANCE_NUMBER"  = tostring(count.index + 1)
  })

  logs {
    application_logs {
      file_system_level = "Information"
    }
    http_logs {
      file_system {
        retention_in_days = 7
        retention_in_mb   = 35
      }
    }
    detailed_error_messages = true
    failed_request_tracing  = true
  }

  identity {
    type = "SystemAssigned"
  }

  lifecycle {
    ignore_changes = [
      app_settings["WEBSITE_RUN_FROM_PACKAGE"]
    ]
  }
}

# ─── Wait for App Services to be fully ready before deploying ─
# App Services need ~30 seconds after creation before Kudu (deployment engine)
# is ready to accept deployments. Without this wait, az webapp deploy
# returns 504 GatewayTimeout because Kudu hasn't started yet.
resource "time_sleep" "wait_for_app_services" {
  create_duration = "30s"
  depends_on      = [azurerm_linux_web_app.apps]
}

# ─── ZIP Deploy to each App Service ─────────────────────────
resource "null_resource" "deploy_app" {
  count = length(var.app_service_names)

  triggers = {
    app_zip_hash = filemd5(var.app_zip_path)
    app_name     = var.app_service_names[count.index]
  }

  provisioner "local-exec" {
    # Single line command - avoids Windows line continuation issues with backslash
    # --async true: don't wait for deployment to complete (avoids 504 timeout)
    command     = "az webapp deploy --resource-group ${var.resource_group_name} --name ${var.app_service_names[count.index]} --src-path ${var.app_zip_path} --type zip --async true"
    interpreter = ["cmd", "/C"]
  }

  depends_on = [time_sleep.wait_for_app_services]
}
