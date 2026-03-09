# Azure Front Door — Technical Reference Guide
> Real-world implementation guide covering Azure Front Door Standard, WAF, Custom Domains, DNS, and full Terraform automation.
> Built and tested end-to-end. Suitable for Interview Preparation and Training.

---

## Table of Contents
1. [Architecture Overview](#1-architecture-overview)
2. [Azure Front Door Concepts](#2-azure-front-door-concepts)
3. [Health Probes & Failover](#3-health-probes--failover)
4. [Custom Domain & DNS](#4-custom-domain--dns)
5. [Web Application Firewall (WAF)](#5-web-application-firewall-waf)
6. [Monitoring & Logging](#6-monitoring--logging)
7. [Terraform IaC](#7-terraform-iac)
8. [Lessons Learned](#8-lessons-learned)
9. [Interview Q&A](#9-interview-qa)

---

## 1. Architecture Overview

```
Internet
    │
    ▼
www.yourdomain.com  (Custom Domain + SSL/TLS)
    │
    ▼
┌─────────────────────────────────────────────────────┐
│              Azure Front Door Standard               │
│                                                     │
│  WAF Policy (Prevention Mode)                       │
│  ├── RateLimitRule   → 100 req/min per IP           │
│  ├── BlockBadBots    → sqlmap/nikto/nmap blocked    │
│  └── GeoFilterRule   → Country allowlist            │
│                                                     │
│  Routes                                             │
│  └── /* → Origin Group → HTTPS Only forwarding     │
│           HTTP → HTTPS redirect enabled             │
│                                                     │
│  Security Headers Rule Set                          │
│  ├── Strict-Transport-Security (HSTS)               │
│  ├── X-Content-Type-Options                         │
│  ├── X-Frame-Options                                │
│  └── X-XSS-Protection                              │
│                                                     │
│  Health Probes: GET /health, HTTPS, 60s interval    │
│  Load Balancing: 50/50 weight, priority 1           │
└──────────────────┬──────────────────────────────────┘
                   │
          ┌────────┴────────┐
          ▼                 ▼
    App Service 1     App Service 2
    Python Flask      Python Flask
    South India       South India
    /health ✅        /health ✅
    /info   ✅        /info   ✅
          │                 │
          └────────┬────────┘
                   ▼
      Log Analytics Workspace
      ├── WAF Logs      (AzureDiagnostics)
      ├── Access Logs   (AzureDiagnostics)
      └── Health Probe Logs
```

### Resource Inventory
| Resource | Type | Purpose |
|----------|------|---------|
| Resource Group | `azurerm_resource_group` | Container for all resources |
| App Service Plan | `azurerm_service_plan` | Hosting plan (Linux, B1 SKU) |
| App Service x2 | `azurerm_linux_web_app` | Python Flask origin servers |
| Front Door Profile | `azurerm_cdn_frontdoor_profile` | CDN/AFD profile (Standard SKU) |
| Front Door Endpoint | `azurerm_cdn_frontdoor_endpoint` | Public entry point |
| Origin Group | `azurerm_cdn_frontdoor_origin_group` | Groups origins for load balancing |
| Origins x2 | `azurerm_cdn_frontdoor_origin` | App Service backends |
| Route | `azurerm_cdn_frontdoor_route` | Traffic routing rules |
| Rule Set | `azurerm_cdn_frontdoor_rule_set` | Security headers |
| Custom Domain | `azurerm_cdn_frontdoor_custom_domain` | www.yourdomain.com |
| DNS Zone | `azurerm_dns_zone` | Azure DNS hosting |
| DNS Records | `azurerm_dns_txt_record` + `azurerm_dns_cname_record` | Validation + routing |
| WAF Policy | `azurerm_cdn_frontdoor_firewall_policy` | Web Application Firewall |
| Security Policy | `azurerm_cdn_frontdoor_security_policy` | WAF ↔ Front Door association |
| Log Analytics | `azurerm_log_analytics_workspace` | Log storage and queries |
| Diagnostic Setting | `azurerm_monitor_diagnostic_setting` | Routes FD logs to LAW |

---

## 2. Azure Front Door Concepts

### SKUs
| Feature | Standard | Premium |
|---------|----------|---------|
| Custom WAF Rules | ✅ | ✅ |
| Microsoft Managed Rules (OWASP/DRS) | ❌ | ✅ |
| Bot Protection | ❌ | ✅ |
| Private Link Origins | ❌ | ✅ |
| Price (approx) | ~$35/month | ~$330/month |

### Key Components

#### Origin Group
- Groups multiple origins (App Services) for load balancing and failover
- Configures health probe settings
- Configures load balancing algorithm

#### Origins
- Individual backend servers (App Services, Storage, custom)
- Each has weight, priority, and health status
- **Critical**: `certificate_name_check_enabled = true` required for HTTPS origins

#### Routes
- Maps URL patterns to origin groups
- Controls HTTP → HTTPS redirect
- Controls forwarding protocol (HTTP / HTTPS / Match)
- Links custom domains to endpoints

#### Rule Sets
- Applied to routes for request/response manipulation
- Actions: URL Redirect, URL Rewrite, Header modification
- **URL Redirect** vs **URL Rewrite**:
  - Redirect → sends 3xx to client, client makes new request
  - Rewrite → modifies request internally, client never knows

### Origin Protocol — Critical Setting
```
Origin Protocol: HTTP  ← ❌ WRONG - causes 403 errors
Origin Protocol: HTTPS ← ✅ CORRECT - App Services require HTTPS
```
> This was the root cause of 403 errors during failover testing.
> Azure App Services redirect HTTP → HTTPS internally,
> causing Front Door to receive unexpected redirects → 403.

### Forwarding Protocol
```hcl
forwarding_protocol    = "HttpsOnly"   # Always forward as HTTPS to origins
https_redirect_enabled = true           # Redirect HTTP clients to HTTPS
```

---

## 3. Health Probes & Failover

### Configuration
```hcl
health_probe {
  path                = "/health"   # Dedicated health endpoint
  protocol            = "Https"     # Must match origin protocol
  request_type        = "GET"       # GET not HEAD - important!
  interval_in_seconds = 60          # Check every 60 seconds
}
```

### Why GET not HEAD?
- `HEAD` method: Azure App Service returns 404 for stopped apps
- `GET` method: Returns proper 503/unhealthy status
- Front Door only marks origin unhealthy on non-2xx responses
- **Lesson**: Always use `GET` for health probes

### Load Balancing Settings
```hcl
load_balancing {
  sample_size                        = 4   # Evaluate last 4 probes
  successful_samples_required        = 3   # Need 3/4 healthy to route traffic
  additional_latency_in_milliseconds = 50  # Latency sensitivity
}
```

### Failover Timing
```
Health probe interval : 60 seconds
Samples required      : 3 failures out of 4
Failover time         : ~3-4 minutes (3 failed probes × 60s)
```

### Flask Health Endpoint
```python
@app.route('/health')
def health():
    return jsonify({
        "status": "healthy",
        "app_service": os.environ.get("APP_SERVICE_NAME"),
        "region": os.environ.get("REGION"),
        "instance": os.environ.get("INSTANCE_NUMBER"),
        "version": "1.0.0",
        "hostname": socket.gethostname()
    }), 200
```

---

## 4. Custom Domain & DNS

### Flow
```
GoDaddy (Registrar)
    └── Nameservers → Azure DNS Nameservers
            │
            ▼
    Azure DNS Zone (yourdomain.com)
    ├── _dnsauth.www  TXT   <validation_token>  ← ownership proof
    └── www           CNAME <endpoint>.azurefd.net ← traffic routing
            │
            ▼
    Azure Front Door
    └── Custom Domain: www.yourdomain.com
        ├── DNS State: Approved ✅
        └── Certificate State: Issued ✅ (auto-provisioned)
```

### Custom Domain Validation Process
1. Create DNS Zone in Azure
2. Update nameservers at registrar (GoDaddy) to Azure DNS
3. Create Front Door custom domain resource → generates validation token
4. Create TXT record: `_dnsauth.www` → `<validation_token>`
5. Create CNAME record: `www` → `<endpoint>.azurefd.net`
6. Front Door verifies TXT record → marks domain as Approved
7. Front Door auto-provisions SSL certificate → 5-20 mins

### Circular Dependency Problem & Fix
```
❌ OLD (circular):
   dns module → needs Front Door validation token
   front_door → needs DNS Zone ID
   = DEADLOCK

✅ FIX (split into 3 modules):
   dns_zone    → creates DNS Zone only (no dependencies)
   front_door  → uses dns_zone_id, creates custom domain
   dns_records → uses validation_token from front_door
```

### Azure Front Door Service Principal
```bash
# Front Door needs DNS Zone Contributor to verify domain ownership
# Must create SP and assign role manually first time
az ad sp create --id ad0e1c7e-6d38-4ba4-9efd-0bc77ba9f037

# Assign DNS Zone Contributor
az role assignment create \
  --role "DNS Zone Contributor" \
  --assignee <sp-object-id> \
  --scope <dns-zone-resource-id>
```

### Important DNS Lessons
- Every time DNS Zone is **deleted and recreated**, Azure assigns **new nameservers**
- Must update nameservers at registrar (GoDaddy) after every recreate
- `lifecycle { prevent_destroy = true }` on DNS Zone avoids this issue
- "Azure Managed DNS" auto-creation of records via portal is **unreliable**
- Terraform explicitly creating TXT + CNAME records is **100% reliable**

---

## 5. Web Application Firewall (WAF)

### WAF Modes
| Mode | Behaviour | Use Case |
|------|-----------|----------|
| **Detection** | Logs matches, never blocks | Testing, initial setup |
| **Prevention** | Actively blocks matches | Production |

> Always start in Detection → review logs → switch to Prevention

### Custom Rules (Standard SKU)

#### Rule 1: Rate Limiting
```hcl
custom_rule {
  name                           = "RateLimitRule"
  type                           = "RateLimitRule"
  priority                       = 1
  rate_limit_duration_in_minutes = 1
  rate_limit_threshold           = 100    # requests per minute per IP
  action                         = "Block"
  match_condition {
    match_variable = "RequestUri"
    operator       = "BeginsWith"
    match_values   = ["/"]
  }
}
```

#### Rule 2: Block Bad Bots
```hcl
custom_rule {
  name     = "BlockBadBots"
  type     = "MatchRule"
  priority = 2
  action   = "Block"
  match_condition {
    match_variable = "RequestHeader"
    selector       = "User-Agent"
    operator       = "Contains"
    match_values   = ["sqlmap", "nikto", "nmap", "masscan"]
    transforms     = ["Lowercase"]
  }
}
```

#### Rule 3: Geo Filtering
```hcl
custom_rule {
  name     = "GeoFilterRule"
  type     = "MatchRule"
  priority = 3
  action   = "Block"
  match_condition {
    match_variable     = "RemoteAddr"
    operator           = "GeoMatch"
    negation_condition = true           # NOT in allowed list = block
    match_values       = ["IN"]         # Allow India only
  }
}
```

### WAF Naming Restriction
> ⚠️ WAF policy names and Security Policy names must be **alphanumeric only** — NO hyphens!
> Hyphens cause WAF to silently fail — policy associates but events never log.

```hcl
# ❌ Wrong
name = "waf-frontdoor-demo"

# ✅ Correct
name = "waffrontdoordemo"
```

### WAF Log Location by SKU
| SKU | Log Table |
|-----|-----------|
| **Standard** | `AzureDiagnostics` where `Category == "FrontDoorWebApplicationFirewallLog"` |
| **Premium** | `AFDWebApplicationFirewallLog` (dedicated table) |

---

## 6. Monitoring & Logging

### Diagnostic Setting Categories
```hcl
enabled_log { category = "FrontDoorWebApplicationFirewallLog" }  # WAF events
enabled_log { category = "FrontDoorAccessLog" }                   # All requests
enabled_log { category = "FrontDoorHealthProbeLog" }              # Probe results
```

### Key KQL Queries

#### All Access Logs
```kusto
AzureDiagnostics
| where ResourceProvider == "MICROSOFT.CDN"
| project TimeGenerated, requestUri_s, httpStatusCode_d, clientIp_s, userAgent_s
| order by TimeGenerated desc
```

#### WAF Detection/Block Events
```kusto
AzureDiagnostics
| where ResourceProvider == "MICROSOFT.CDN"
| where Category == "FrontDoorWebApplicationFirewallLog"
| project TimeGenerated, clientIP_s, requestUri_s, action_s, ruleName_s, policy_s
| order by TimeGenerated desc
```

#### Combined Access + WAF View
```kusto
AzureDiagnostics
| where ResourceProvider == "MICROSOFT.CDN"
| where TimeGenerated > ago(1h)
| where Category in ("FrontDoorAccessLog", "FrontDoorWebApplicationFirewallLog")
| project TimeGenerated, Category,
    ClientIP    = clientIP_s,
    RequestUri  = requestUri_s,
    HttpStatus  = httpStatusCode_d,
    UserAgent   = userAgent_s,
    WAFAction   = action_s,
    WAFRule     = ruleName_s
| order by TimeGenerated desc
```

#### WAF Summary by Rule
```kusto
AzureDiagnostics
| where ResourceProvider == "MICROSOFT.CDN"
| where Category == "FrontDoorWebApplicationFirewallLog"
| summarize Count = count() by ruleName_s, action_s
| order by Count desc
```

#### Top Blocked IPs
```kusto
AzureDiagnostics
| where ResourceProvider == "MICROSOFT.CDN"
| where Category == "FrontDoorWebApplicationFirewallLog"
| where action_s == "Block"
| summarize BlockCount = count() by clientIP_s, ruleName_s
| order by BlockCount desc
```

---

## 7. Terraform IaC

### Module Structure
```
frontdoor-terraform/
├── providers.tf          # azurerm, azuread, random, archive, time
├── variables.tf          # All input variables
├── locals.tf             # Naming conventions, computed values
├── main.tf               # Module orchestration (6 steps)
├── outputs.tf            # All outputs + test commands
├── terraform.tfvars      # Environment-specific values
└── modules/
    ├── app_services/     # App Service Plan + Apps + ZIP deploy
    ├── dns_zone/         # DNS Zone only (no dependencies)
    ├── dns_records/      # TXT + CNAME records (depends on FD token)
    ├── front_door/       # FD Profile, Endpoint, Origins, Route, Domain
    └── waf/              # WAF Policy, LAW, Diagnostic Settings
```

### Deployment Order (main.tf)
```
Step 1: dns_zone          (no dependencies)
Step 2: app_services      (no dependencies)
Step 3: SP role assignment (depends on dns_zone)
Step 4: front_door        (depends on dns_zone + app_services + SP role)
Step 5: dns_records       (depends on front_door validation token)
Step 6: waf               (depends on front_door domain IDs)
```

### Key Fixes Applied in Terraform

#### Fix 1: Windows CMD line continuation
```hcl
# ❌ Linux style (fails on Windows)
command = <<-EOT
  az webapp deploy \
    --name ${name} \
EOT

# ✅ Windows compatible
provisioner "local-exec" {
  command     = "az webapp deploy --name ${name} --async true"
  interpreter = ["cmd", "/C"]
}
```

#### Fix 2: App Service deployment timeout
```hcl
# Wait 30s for Kudu to be ready before deploying
resource "time_sleep" "wait_for_app_services" {
  create_duration = "30s"
  depends_on      = [azurerm_linux_web_app.apps]
}
```

#### Fix 3: Custom domain resource naming
```hcl
# ❌ Causes BadRequest on re-deploy
name = replace(var.custom_domain_fqdn, ".", "-")

# ✅ Random suffix avoids conflict
name = "${replace(local.custom_domain_fqdn, ".", "-")}-${random_string.domain_suffix.result}"
```

#### Fix 4: WAF alphanumeric naming
```hcl
# ❌ Hyphens cause silent WAF logging failure
waf_policy_name = "${local.name_prefix}-waf-${local.suffix}"

# ✅ Remove all hyphens
waf_policy_name = "${replace(local.name_prefix, "-", "")}waf${local.suffix}"
```

#### Fix 5: azuread provider deprecated attribute
```hcl
# ❌ Deprecated
data "azuread_service_principal" "frontdoor" {
  application_id = var.frontdoor_sp_app_id
}

# ✅ Current
data "azuread_service_principal" "frontdoor" {
  client_id = var.frontdoor_sp_app_id
}
```

### Providers Required
```hcl
azurerm = "~> 3.90.0"   # Azure resources
azuread = "~> 2.47.0"   # Azure AD SP lookup
random  = "~> 3.6.0"    # Random suffixes
archive = "~> 2.4.0"    # ZIP app package
time    = "~> 0.11.0"   # time_sleep resource
```

### Running the Code
```bash
# First time setup
terraform init

# Preview changes
terraform plan

# Deploy all resources (~10-15 mins)
terraform apply

# Destroy all resources
terraform destroy
```

---

## 8. Lessons Learned

| # | Issue | Root Cause | Fix |
|---|-------|-----------|-----|
| 1 | 403 errors after failover | Origin protocol set to HTTP | Set `forwarding_protocol = "HttpsOnly"` |
| 2 | Health probe not detecting stopped app | HEAD method returns wrong status | Change probe method to `GET` |
| 3 | URL redirect not working | Used URL Rewrite instead of URL Redirect | Use Redirect action, set destination host |
| 4 | Front Door changes take time | Global propagation delay | Wait 5-10 mins after config changes |
| 5 | BadRequest on custom domain create | Azure adds random suffix to domain resource name | Add random suffix to resource name in Terraform |
| 6 | DNS Zone gets new nameservers | DNS Zone deleted and recreated | Use `prevent_destroy = true` or note NS after each deploy |
| 7 | "Azure Managed DNS" doesn't auto-create records | Portal/API limitation | Create TXT + CNAME records explicitly in Terraform |
| 8 | Circular dependency DNS ↔ Front Door | DNS needs FD token, FD needs DNS Zone ID | Split DNS module into `dns_zone` + `dns_records` |
| 9 | WAF events not logging | WAF policy/security policy names had hyphens | Use alphanumeric names only |
| 10 | WAF table not in Log Analytics | Standard SKU uses AzureDiagnostics not AFDWebApplicationFirewallLog | Query `AzureDiagnostics` with `Category == "FrontDoorWebApplicationFirewallLog"` |
| 11 | `az webapp deploy` fails on Windows | Backslash line continuation not supported in CMD | Single line command + `interpreter = ["cmd", "/C"]` |
| 12 | 504 timeout on ZIP deploy | App Service Kudu not ready immediately after creation | Add `time_sleep` of 30s before deploying |
| 13 | `application_id` deprecated in azuread | Provider updated to use `client_id` | Use `client_id` attribute |
| 14 | `app_service {}` block in provider | Not a valid features block | Remove it from provider config |

---

## 9. Interview Q&A

**Q: What is Azure Front Door and when would you use it?**
> Azure Front Door is a global CDN and load balancer that operates at Layer 7 (HTTP/HTTPS). Use it when you need global load balancing, SSL offload, WAF, URL-based routing, and failover across multiple regions. Ideal for web applications requiring high availability and low latency globally.

**Q: What's the difference between Front Door Standard and Premium?**
> Standard supports custom WAF rules, custom domains, CDN, and global load balancing. Premium adds Microsoft-managed rule sets (OWASP/DRS), bot protection, and Private Link for origins. Premium costs ~10x more than Standard.

**Q: How does Front Door failover work?**
> Front Door uses health probes to monitor origin health. If an origin fails the required number of consecutive probes (e.g., 3 out of 4), Front Door marks it unhealthy and stops routing traffic to it. Traffic is automatically rerouted to healthy origins. Failover time = probe interval × required failures.

**Q: Why must the health probe use GET instead of HEAD?**
> Azure App Services return incorrect status codes for HEAD requests when stopped. GET returns proper 503/error responses that Front Door interprets as unhealthy. Using HEAD can cause Front Door to incorrectly mark a stopped app as healthy, leading to 403 errors for users.

**Q: What was the root cause of 403 errors during failover testing?**
> The origin protocol was set to HTTP instead of HTTPS. Azure App Services automatically redirect HTTP to HTTPS (301). Front Door received this redirect and returned 403 to clients. Fix: set `forwarding_protocol = "HttpsOnly"` so Front Door communicates with origins over HTTPS directly.

**Q: How does custom domain validation work with Front Door?**
> Front Door generates a unique validation token when you create a custom domain resource. You place this token in a TXT record (`_dnsauth.<subdomain>`) in your DNS zone. Front Door polls this record and once verified, provisions an SSL certificate automatically via DigiCert/Let's Encrypt. The CNAME record points your domain to the Front Door endpoint.

**Q: How did you resolve the circular dependency in Terraform between DNS and Front Door?**
> The original DNS module needed Front Door's validation token (only available after FD creates the custom domain), but Front Door needed the DNS Zone ID (only available after DNS is created). Fixed by splitting the DNS module into two: `dns_zone` (creates the zone, no dependencies) and `dns_records` (creates TXT + CNAME, depends on Front Door token).

**Q: What is WAF Detection vs Prevention mode?**
> Detection mode logs all rule matches but never blocks traffic — safe for initial testing. Prevention mode actively blocks matching requests (returns 403). Best practice: deploy in Detection mode first, review logs to ensure no false positives, then switch to Prevention mode.

**Q: Why were WAF events not appearing in Log Analytics?**
> Two issues: (1) WAF policy and security policy names contained hyphens — Azure requires alphanumeric names only for these resources. Hyphens cause silent failure where WAF appears active but never logs events. (2) Front Door Standard SKU logs WAF events to `AzureDiagnostics` table (not `AFDWebApplicationFirewallLog` which is Premium SKU only).

**Q: How do you manage Infrastructure as Code for a complex setup like this?**
> Using Terraform with a modular structure. Each concern is isolated in its own module (app_services, dns_zone, dns_records, front_door, waf). The root `main.tf` orchestrates modules in the correct dependency order. Variables are externalised in `terraform.tfvars` so the same code can deploy to different environments by changing one file.

---

*Document generated from real-world Azure Front Door implementation*
*Technologies: Azure Front Door Standard, Azure App Service, Azure DNS, Azure WAF, Terraform, Python Flask*
