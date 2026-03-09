# ─── Azure DNS Zone ───────────────────────────────────────────
# This module ONLY creates the DNS Zone.
# It has NO dependency on Front Door - this intentionally breaks the
# circular dependency: dns_zone → front_door → dns_records
#
# Dependency order:
#   dns_zone → (provides zone ID to front_door)
#   front_door → (provides validation token to dns_records)
#   dns_records → (creates TXT + CNAME once token is known)

resource "azurerm_dns_zone" "zone" {
  name                = var.domain_name
  resource_group_name = var.resource_group_name
  tags                = var.tags
}
