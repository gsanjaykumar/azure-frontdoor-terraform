# Azure Front Door — Terraform IaC

> Fully automated deployment of Azure Front Door Standard with WAF, custom domain, SSL, DNS, and Python Flask origin servers.

[![Terraform](https://img.shields.io/badge/Terraform-≥1.5.0-7B42BC?logo=terraform)](https://www.terraform.io/)
[![Azure](https://img.shields.io/badge/Azure-Front%20Door%20Standard-0089D6?logo=microsoft-azure)](https://azure.microsoft.com/)

---

## Architecture

```
Internet
    │
    ▼
www.yourdomain.com  (Custom Domain + SSL/TLS)
    │
    ▼
┌─────────────────────────────────────────────┐
│         Azure Front Door Standard            │
│  WAF Policy    → Rate Limit, Bad Bots, Geo  │
│  Route         → /* HTTPS Only              │
│  Security      → HSTS, X-Frame, XSS headers │
│  Health Probes → GET /health every 60s      │
└──────────────┬──────────────────────────────┘
               │
       ┌───────┴───────┐
       ▼               ▼
  App Service 1   App Service 2
  Python Flask    Python Flask
  /health  /info  /health  /info
```

---

## Features

- ✅ **Azure Front Door Standard** — global load balancing + CDN
- ✅ **WAF Policy** — Rate limiting, bad bot blocking, geo filtering
- ✅ **Custom Domain** — automated DNS validation + SSL certificate
- ✅ **Azure DNS Zone** — TXT + CNAME records created automatically
- ✅ **Python Flask App** — deployed via ZIP deploy to both App Services
- ✅ **Security Headers** — HSTS, X-Frame-Options, XSS Protection
- ✅ **Log Analytics** — WAF logs, access logs, health probe logs
- ✅ **Fully Modular** — each concern in its own Terraform module
- ✅ **Windows Compatible** — tested on Windows with PowerShell + Azure CLI

---

## Prerequisites

| Tool | Version | Install |
|------|---------|---------|
| Terraform | >= 1.5.0 | [terraform.io](https://www.terraform.io/downloads) |
| Azure CLI | Latest | [aka.ms/installazurecliwindows](https://aka.ms/installazurecliwindows) |
| Azure Subscription | - | [portal.azure.com](https://portal.azure.com) |
| Domain Name | - | GoDaddy / any registrar |

---

## Quick Start

### 1. Clone the repository
```bash
git clone https://github.com/<your-username>/azure-frontdoor-terraform.git
cd azure-frontdoor-terraform
```

### 2. Login to Azure
```bash
az login --tenant <your-tenant-id>
az account set --subscription "<your-subscription-id>"
```

### 3. Configure variables
```bash
cp terraform.tfvars.example terraform.tfvars
# Edit terraform.tfvars with your values
```

> ⚠️ Set your real `domain_name` in `terraform.tfvars`

### 4. Deploy
```bash
terraform init
terraform plan
terraform apply
```

### 5. Update nameservers at your domain registrar
After apply, Terraform outputs DNS nameservers:
```bash
terraform output dns_name_servers
```
Update these 4 nameservers in GoDaddy (or your registrar).

### 6. Wait for domain validation + SSL (~10-20 mins)
```bash
# Check DNS is resolving
nslookup www.yourdomain.com

# Test Front Door endpoint
curl https://<endpoint>.azurefd.net/health

# Test custom domain (after SSL is ready)
curl https://www.yourdomain.com/health
```

---

## Module Structure

```
├── providers.tf              # Provider versions
├── variables.tf              # Input variables
├── locals.tf                 # Naming conventions
├── main.tf                   # Module orchestration
├── outputs.tf                # Outputs + test commands
├── terraform.tfvars.example  # Variable template
├── app/                      # Python Flask application
│   ├── app.py
│   └── requirements.txt
└── modules/
    ├── dns_zone/             # Azure DNS Zone (no dependencies)
    ├── app_services/         # App Service Plan + Apps + ZIP deploy
    ├── front_door/           # Front Door Profile, Endpoint, Origins, Route, Domain
    ├── dns_records/          # TXT + CNAME records (depends on Front Door token)
    └── waf/                  # WAF Policy, Log Analytics, Diagnostic Settings
```

### Deployment Order
```
dns_zone → app_services → SP role assignment → front_door → dns_records → waf
```

---

## Configuration Reference

### Key Variables (`terraform.tfvars`)

| Variable | Default | Description |
|----------|---------|-------------|
| `project_name` | `frontdoor-demo` | Used in all resource names |
| `environment` | `dev` | Environment suffix |
| `location` | `South India` | Azure region |
| `app_count` | `2` | Number of App Services (1-5) |
| `front_door_sku` | `Standard_AzureFrontDoor` | Standard or Premium |
| `health_probe_method` | `GET` | Always use GET not HEAD |
| `health_probe_interval` | `60` | Seconds between probes |
| `domain_name` | - | Your root domain (required) |
| `subdomain` | `www` | Subdomain prefix |
| `enable_waf` | `true` | Enable WAF policy |
| `waf_mode` | `Detection` | Detection → Prevention |
| `waf_allowed_countries` | `["IN"]` | Geo filter allowlist |

---

## WAF Rules

| Rule | Priority | Type | Action |
|------|----------|------|--------|
| `RateLimitRule` | 1 | Rate Limit | Block > 100 req/min/IP |
| `BlockBadBots` | 2 | Match | Block sqlmap/nikto/nmap/masscan |
| `GeoFilterRule` | 3 | Match | Block non-allowed countries |

### WAF Log Queries (Log Analytics)

```kusto
// All WAF events
AzureDiagnostics
| where ResourceProvider == "MICROSOFT.CDN"
| where Category == "FrontDoorWebApplicationFirewallLog"
| project TimeGenerated, clientIP_s, requestUri_s, action_s, ruleName_s
| order by TimeGenerated desc

// Combined access + WAF view
AzureDiagnostics
| where ResourceProvider == "MICROSOFT.CDN"
| where Category in ("FrontDoorAccessLog", "FrontDoorWebApplicationFirewallLog")
| project TimeGenerated, Category, clientIP_s, requestUri_s,
    httpStatusCode_d, userAgent_s, action_s, ruleName_s
| order by TimeGenerated desc
```

> ℹ️ **Note**: Front Door Standard WAF logs go to `AzureDiagnostics`.
> `AFDWebApplicationFirewallLog` table is **Premium SKU only**.

---

## Flask Application Endpoints

| Endpoint | Response |
|----------|---------|
| `GET /` | HTML page with app instance info |
| `GET /health` | JSON health status (used by health probe) |
| `GET /info` | JSON app details (name, region, instance) |

---

## Destroy

```bash
terraform destroy
```

> ⚠️ If destroy times out on Front Door, run again or delete resource group manually via portal.
> After destroy, Azure DNS Zone gets new nameservers — update at your registrar before next deploy.

---

## Known Issues & Fixes

| Issue | Fix Applied |
|-------|------------|
| 403 errors during failover | Origin protocol set to HTTPS |
| Health probe not detecting failures | Using GET not HEAD |
| BadRequest on custom domain create | Random suffix in resource name |
| Circular dependency DNS ↔ Front Door | Split into `dns_zone` + `dns_records` modules |
| WAF events not logging | Alphanumeric names only (no hyphens) |
| WAF table missing in Log Analytics | Standard SKU uses `AzureDiagnostics` |
| 504 timeout on ZIP deploy | `time_sleep` 30s before deploy |
| Windows line continuation error | Single line + `interpreter = ["cmd", "/C"]` |

---

## Security Notes

- `terraform.tfvars` is gitignored — never commit real values
- `terraform.tfstate` is gitignored — contains sensitive data
- Use Azure Key Vault or Terraform Cloud for state in production
- WAF starts in Detection mode — review logs before switching to Prevention

---

## Reference

- [TECHNICAL_REFERENCE.md](./TECHNICAL_REFERENCE.md) — Detailed technical guide for interview prep and training
- [Azure Front Door Docs](https://docs.microsoft.com/azure/frontdoor/)
- [Terraform azurerm Provider](https://registry.terraform.io/providers/hashicorp/azurerm/latest/docs)
