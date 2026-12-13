# The curated baseline catalog: sensible, enterprise-grade BUILT-IN policies, assigned individually.
# Microsoft maintains the definitions; this file only records which ones the baseline offers and how
# they are assigned by default. Every GUID, display name, parameter name, allowed-effect list, and role
# requirement below was checked against the live platform (az policy definition list and
# az policy set-definition list) on 2026-12-13; do not edit from memory, re-check.
#
# Catalog entry shape:
#   policy_id            - full resource id of the built-in definition (or initiative when is_set).
#   is_set               - true when the entry is an initiative (policy set definition).
#   display_name         - the built-in's display name (assignment display name derives from it).
#   category             - the built-in's category, recorded for documentation.
#   description          - what the policy does and why the baseline includes it.
#   effect_parameter     - name of the definition's effect parameter, or null when the effect is fixed.
#   allowed_effects      - values the effect parameter accepts (empty when fixed).
#   default_effect       - the baseline's chosen default (hard guardrails Deny, noisy ones Audit).
#   default_parameters   - non-effect parameter defaults the baseline applies.
#   required_parameters  - parameter names the caller MUST supply for the entry to be valid.
#   default_enforce      - default enforcement mode (false = DoNotEnforce, an audit-style rollout for
#                          fixed-Deny policies such as the require-tag pair).
#   identity_role_definition_ids - role definition GUIDs a Modify/DeployIfNotExists assignment's
#                          managed identity needs; non-empty marks the entry as identity-bearing.
locals {
  # Keys a release removed, with what to use now, so an upgrade fails with directions rather than only
  # a list of valid keys.
  retired_catalog_keys = {
    activity_log_profile = "It was removed in 5.0.0 because legacy log profiles are retired: use activity_log_to_workspace, which streams the Activity Log through a diagnostic setting. "
  }

  baseline_catalog = {
    # ---------- General / governance ----------
    allowed_locations = {
      policy_id                    = "/providers/Microsoft.Authorization/policyDefinitions/e56962a6-4747-49cd-b67b-bf8b01975c4c"
      is_set                       = false
      display_name                 = "Allowed locations"
      category                     = "General"
      description                  = "Restricts the regions resources can be deployed to. Configure listOfAllowedLocations."
      effect_parameter             = "effect"
      allowed_effects              = ["Audit", "Deny", "Disabled"]
      default_effect               = "Deny"
      default_parameters           = {}
      required_parameters          = ["listOfAllowedLocations"]
      default_enforce              = true
      identity_role_definition_ids = []
    }
    allowed_locations_resource_groups = {
      policy_id                    = "/providers/Microsoft.Authorization/policyDefinitions/e765b5de-1225-4ba3-bd56-1ac6695af988"
      is_set                       = false
      display_name                 = "Allowed locations for resource groups"
      category                     = "General"
      description                  = "Restricts the regions resource groups can be created in. Configure listOfAllowedLocations."
      effect_parameter             = "effect"
      allowed_effects              = ["Audit", "Deny", "Disabled"]
      default_effect               = "Deny"
      default_parameters           = {}
      required_parameters          = ["listOfAllowedLocations"]
      default_enforce              = true
      identity_role_definition_ids = []
    }
    not_allowed_resource_types = {
      policy_id                    = "/providers/Microsoft.Authorization/policyDefinitions/6c112d4e-5bc7-47ae-a041-ea2d9dccd749"
      is_set                       = false
      display_name                 = "Not allowed resource types"
      category                     = "General"
      description                  = "Blocks a deny-list of resource types. Configure listOfResourceTypesNotAllowed."
      effect_parameter             = "effect"
      allowed_effects              = ["Audit", "Deny", "Disabled"]
      default_effect               = "Deny"
      default_parameters           = {}
      required_parameters          = ["listOfResourceTypesNotAllowed"]
      default_enforce              = true
      identity_role_definition_ids = []
    }
    allowed_vm_skus = {
      policy_id                    = "/providers/Microsoft.Authorization/policyDefinitions/cccc23c7-8427-4f53-ad12-b6a63eb452b3"
      is_set                       = false
      display_name                 = "Allowed virtual machine size SKUs"
      category                     = "Compute"
      description                  = "Restricts VM sizes to an approved list (cost control). The effect is fixed (Deny). Configure listOfAllowedSKUs."
      effect_parameter             = null
      allowed_effects              = []
      default_effect               = null
      default_parameters           = {}
      required_parameters          = ["listOfAllowedSKUs"]
      default_enforce              = true
      identity_role_definition_ids = []
    }
    audit_custom_rbac_roles = {
      policy_id                    = "/providers/Microsoft.Authorization/policyDefinitions/a451c1ef-c6ca-483d-87ed-f49761e3ffb5"
      is_set                       = false
      display_name                 = "Audit usage of custom RBAC roles"
      category                     = "General"
      description                  = "Surfaces custom RBAC roles so privileged access stays reviewable."
      effect_parameter             = "effect"
      allowed_effects              = ["Audit", "Disabled"]
      default_effect               = "Audit"
      default_parameters           = {}
      required_parameters          = []
      default_enforce              = true
      identity_role_definition_ids = []
    }

    # ---------- Storage ----------
    storage_secure_transfer = {
      policy_id                    = "/providers/Microsoft.Authorization/policyDefinitions/404c3081-a854-4457-ae30-26a93ef643f9"
      is_set                       = false
      display_name                 = "Secure transfer to storage accounts should be enabled"
      category                     = "Storage"
      description                  = "Requires HTTPS-only access to storage accounts."
      effect_parameter             = "effect"
      allowed_effects              = ["Audit", "Deny", "Disabled"]
      default_effect               = "Deny"
      default_parameters           = {}
      required_parameters          = []
      default_enforce              = true
      identity_role_definition_ids = []
    }
    storage_deny_public_access = {
      policy_id                    = "/providers/Microsoft.Authorization/policyDefinitions/4fa4b6c0-31ca-4c0d-b10d-24b96f62a751"
      is_set                       = false
      display_name                 = "Storage account public access should be disallowed"
      category                     = "Storage"
      description                  = "Blocks anonymous public read access to blob containers."
      effect_parameter             = "effect"
      allowed_effects              = ["audit", "Audit", "deny", "Deny", "disabled", "Disabled"]
      default_effect               = "Deny"
      default_parameters           = {}
      required_parameters          = []
      default_enforce              = true
      identity_role_definition_ids = []
    }
    storage_minimum_tls = {
      policy_id                    = "/providers/Microsoft.Authorization/policyDefinitions/fe83a0eb-a853-422d-aac2-1bffd182c5d0"
      is_set                       = false
      display_name                 = "Storage accounts should have the specified minimum TLS version"
      category                     = "Storage"
      description                  = "Enforces a TLS floor on storage accounts (defaults to TLS1_2)."
      effect_parameter             = "effect"
      allowed_effects              = ["Audit", "Deny", "Disabled"]
      default_effect               = "Deny"
      default_parameters           = { minimumTlsVersion = "TLS1_2" }
      required_parameters          = []
      default_enforce              = true
      identity_role_definition_ids = []
    }
    storage_restrict_network_access = {
      policy_id                    = "/providers/Microsoft.Authorization/policyDefinitions/34c877ad-507e-4c82-993e-3452a6e0ad3c"
      is_set                       = false
      display_name                 = "Storage accounts should restrict network access"
      category                     = "Storage"
      description                  = "Flags storage accounts whose firewall default action is Allow. Audit by default: denying breaks common bootstrap flows, escalate deliberately."
      effect_parameter             = "effect"
      allowed_effects              = ["Audit", "Deny", "Disabled"]
      default_effect               = "Audit"
      default_parameters           = {}
      required_parameters          = []
      default_enforce              = true
      identity_role_definition_ids = []
    }

    # ---------- Key Vault ----------
    keyvault_soft_delete = {
      policy_id                    = "/providers/Microsoft.Authorization/policyDefinitions/1e66c121-a66a-4b1f-9b83-0fd99bf0fc2d"
      is_set                       = false
      display_name                 = "Key vaults should have soft delete enabled"
      category                     = "Key Vault"
      description                  = "Requires soft delete so deleted vaults and secrets are recoverable."
      effect_parameter             = "effect"
      allowed_effects              = ["Audit", "Deny", "Disabled"]
      default_effect               = "Deny"
      default_parameters           = {}
      required_parameters          = []
      default_enforce              = true
      identity_role_definition_ids = []
    }
    keyvault_purge_protection = {
      policy_id                    = "/providers/Microsoft.Authorization/policyDefinitions/0b60c0b2-2dc2-4e1c-b5c9-abbed971de53"
      is_set                       = false
      display_name                 = "Key vaults should have deletion protection enabled"
      category                     = "Key Vault"
      description                  = "Flags vaults without purge protection. Audit by default: Deny blocks legitimate short-lived vaults, escalate deliberately where vaults hold production material."
      effect_parameter             = "effect"
      allowed_effects              = ["Audit", "Deny", "Disabled"]
      default_effect               = "Audit"
      default_parameters           = {}
      required_parameters          = []
      default_enforce              = true
      identity_role_definition_ids = []
    }
    keyvault_firewall_enabled = {
      policy_id                    = "/providers/Microsoft.Authorization/policyDefinitions/55615ac9-af46-4a59-874e-391cc3dfb490"
      is_set                       = false
      display_name                 = "Azure Key Vault should have firewall enabled or public network access disabled"
      category                     = "Key Vault"
      description                  = "Requires a vault firewall (default action Deny) or public network access off. A firewalled vault with allow-listed IPs stays compliant."
      effect_parameter             = "effect"
      allowed_effects              = ["Audit", "Deny", "Disabled"]
      default_effect               = "Deny"
      default_parameters           = {}
      required_parameters          = []
      default_enforce              = true
      identity_role_definition_ids = []
    }

    # ---------- Network / compute ----------
    nic_no_public_ips = {
      policy_id                    = "/providers/Microsoft.Authorization/policyDefinitions/83a86a26-fd1f-447c-b59d-e51f44264114"
      is_set                       = false
      display_name                 = "Network interfaces should not have public IPs"
      category                     = "Network"
      description                  = "Blocks public IPs directly on NICs (the effect is fixed Deny); publish through load balancers, gateways, or Bastion instead."
      effect_parameter             = null
      allowed_effects              = []
      default_effect               = null
      default_parameters           = {}
      required_parameters          = []
      default_enforce              = true
      identity_role_definition_ids = []
    }
    subnet_nsg = {
      policy_id                    = "/providers/Microsoft.Authorization/policyDefinitions/e71308d3-144b-4262-b144-efdc3cc90517"
      is_set                       = false
      display_name                 = "Subnets should be associated with a Network Security Group"
      category                     = "Security Center"
      description                  = "Surfaces subnets with no NSG attached."
      effect_parameter             = "effect"
      allowed_effects              = ["AuditIfNotExists", "Disabled"]
      default_effect               = "AuditIfNotExists"
      default_parameters           = {}
      required_parameters          = []
      default_enforce              = true
      identity_role_definition_ids = []
    }
    vm_management_ports_closed = {
      policy_id                    = "/providers/Microsoft.Authorization/policyDefinitions/22730e10-96f6-4aac-ad84-9383d35b5917"
      is_set                       = false
      display_name                 = "Management ports should be closed on your virtual machines"
      category                     = "Security Center"
      description                  = "Surfaces VMs with open management ports (RDP/SSH) exposed to the internet."
      effect_parameter             = "effect"
      allowed_effects              = ["AuditIfNotExists", "Disabled"]
      default_effect               = "AuditIfNotExists"
      default_parameters           = {}
      required_parameters          = []
      default_enforce              = true
      identity_role_definition_ids = []
    }

    # ---------- App Service / SQL ----------
    appservice_https_only = {
      policy_id                    = "/providers/Microsoft.Authorization/policyDefinitions/a4af4a39-4135-47fb-b175-47fbdf85311d"
      is_set                       = false
      display_name                 = "App Service apps should only be accessible over HTTPS"
      category                     = "App Service"
      description                  = "Requires HTTPS-only on App Service apps."
      effect_parameter             = "effect"
      allowed_effects              = ["Audit", "Disabled", "Deny"]
      default_effect               = "Deny"
      default_parameters           = {}
      required_parameters          = []
      default_enforce              = true
      identity_role_definition_ids = []
    }
    appservice_latest_tls = {
      policy_id                    = "/providers/Microsoft.Authorization/policyDefinitions/f0e6e85b-9b9f-4a4b-b67b-f730d42f1b0b"
      is_set                       = false
      display_name                 = "App Service apps should use the latest TLS version"
      category                     = "App Service"
      description                  = "Surfaces App Service apps below the latest TLS version."
      effect_parameter             = "effect"
      allowed_effects              = ["AuditIfNotExists", "Disabled"]
      default_effect               = "AuditIfNotExists"
      default_parameters           = {}
      required_parameters          = []
      default_enforce              = true
      identity_role_definition_ids = []
    }
    sql_minimum_tls = {
      policy_id                    = "/providers/Microsoft.Authorization/policyDefinitions/32e6bbec-16b6-44c2-be37-c5b672d103cf"
      is_set                       = false
      display_name                 = "Azure SQL Database should be running TLS version 1.2 or newer"
      category                     = "SQL"
      description                  = "Enforces a TLS floor on Azure SQL logical servers."
      effect_parameter             = "effect"
      allowed_effects              = ["Audit", "Disabled", "Deny"]
      default_effect               = "Deny"
      default_parameters           = {}
      required_parameters          = []
      default_enforce              = true
      identity_role_definition_ids = []
    }

    # ---------- Tags ----------
    # The require-tag pair have a FIXED Deny effect, so their audit-style rollout lever is enforcement
    # mode: they default to enforce = false (DoNotEnforce, compliance is evaluated and reported but
    # nothing is blocked). Set enforce = true per entry when ready to hard-require the tag.
    require_tag_on_resource_groups = {
      policy_id                    = "/providers/Microsoft.Authorization/policyDefinitions/96670d01-0a4d-4649-9c89-2d3abc0a5025"
      is_set                       = false
      display_name                 = "Require a tag on resource groups"
      category                     = "Tags"
      description                  = "Requires the named tag on resource groups (fixed Deny; rolled out in DoNotEnforce by default). Configure tagName."
      effect_parameter             = null
      allowed_effects              = []
      default_effect               = null
      default_parameters           = {}
      required_parameters          = ["tagName"]
      default_enforce              = false
      identity_role_definition_ids = []
    }
    require_tag_on_resources = {
      policy_id                    = "/providers/Microsoft.Authorization/policyDefinitions/871b6d14-10aa-478d-b590-94f262ecfa99"
      is_set                       = false
      display_name                 = "Require a tag on resources"
      category                     = "Tags"
      description                  = "Requires the named tag on resources (fixed Deny; rolled out in DoNotEnforce by default). Configure tagName."
      effect_parameter             = null
      allowed_effects              = []
      default_effect               = null
      default_parameters           = {}
      required_parameters          = ["tagName"]
      default_enforce              = false
      identity_role_definition_ids = []
    }
    inherit_tag_from_rg = {
      policy_id                    = "/providers/Microsoft.Authorization/policyDefinitions/ea3f2387-9b95-492a-a190-fcdc54f7b070"
      is_set                       = false
      display_name                 = "Inherit a tag from the resource group if missing"
      category                     = "Tags"
      description                  = "Modify policy: copies the named tag from the resource group onto resources missing it. The assignment gets a system-assigned identity and the module grants it the Contributor role the definition requires. Configure tagName; module-level location is required."
      effect_parameter             = null
      allowed_effects              = []
      default_effect               = null
      default_parameters           = {}
      required_parameters          = ["tagName"]
      default_enforce              = true
      identity_role_definition_ids = ["b24988ac-6180-42a0-ab88-20f7382dd24c"] # Contributor, per the definition's roleDefinitionIds
    }

    # ---------- Monitoring ----------
    # Replaces 4.x's activity_log_profile: legacy log profiles stopped accepting new profiles in
    # September 2025 and were converted to diagnostic settings on 15 September 2026, so a policy
    # asking for one now points at a retired feature.
    activity_log_to_workspace = {
      policy_id                    = "/providers/Microsoft.Authorization/policyDefinitions/2465583e-4e78-4c15-b6be-a36cbc7c8b0f"
      is_set                       = false
      display_name                 = "Configure Azure Activity logs to stream to specified Log Analytics workspace"
      category                     = "Monitoring"
      description                  = "Deploys a subscription diagnostic setting sending the Activity Log to a Log Analytics workspace. Configure logAnalytics (the workspace resource id); when the workspace sits outside the assignment scope, grant the assignment's identity Log Analytics Contributor on it as well."
      effect_parameter             = "effect"
      allowed_effects              = ["DeployIfNotExists", "Disabled"]
      default_effect               = "DeployIfNotExists"
      default_parameters           = {}
      required_parameters          = ["logAnalytics"]
      default_enforce              = true
      identity_role_definition_ids = ["749f88d5-cbae-40b8-bcfc-e573ddc772fa", "92aaf0da-9dab-42b6-94a3-d43ce8d16293"] # Monitoring Contributor, Log Analytics Contributor
    }

    diagnostics_to_workspace = {
      policy_id                    = "/providers/Microsoft.Authorization/policySetDefinitions/0884adba-2312-4468-abeb-5422caed1038"
      is_set                       = true
      display_name                 = "Enable allLogs category group resource logging for supported resources to Log Analytics"
      category                     = "Monitoring"
      description                  = "Deploys a diagnostic setting sending the allLogs category group to a Log Analytics workspace, for about 140 resource types. Configure logAnalytics (the workspace resource id); AuditIfNotExists reports the missing settings without creating them."
      effect_parameter             = "effect"
      allowed_effects              = ["DeployIfNotExists", "AuditIfNotExists", "Disabled"]
      default_effect               = "DeployIfNotExists"
      default_parameters           = {}
      required_parameters          = ["logAnalytics"]
      default_enforce              = true
      identity_role_definition_ids = ["92aaf0da-9dab-42b6-94a3-d43ce8d16293"] # Log Analytics Contributor, per the members' roleDefinitionIds
    }

    # ---------- Defender for Cloud ----------
    defender_plans = {
      policy_id                    = "/providers/Microsoft.Authorization/policySetDefinitions/f08c57cd-dbd6-49a4-a85e-9ae77ac959b0"
      is_set                       = true
      display_name                 = "Configure Microsoft Defender for Cloud plans"
      category                     = "Security Center"
      description                  = "Turns on the Defender for Cloud plans on every subscription in scope. The plans are billed per resource, so price them before assigning; the initiative takes no parameters, so narrow it with not_scopes or an exemption."
      effect_parameter             = null
      allowed_effects              = []
      default_effect               = null
      default_parameters           = {}
      required_parameters          = []
      default_enforce              = true
      identity_role_definition_ids = ["8e3af657-a8ff-443c-a75c-2fe8c4bcb635", "fb1c8493-542b-48eb-b624-b4c8fea62acd"] # per the members' roleDefinitionIds
    }

    # ---------- Benchmarks and regulatory compliance ----------
    # Whole built-in initiatives, for reporting against a standard. Every member of these resolves to
    # Audit, AuditIfNotExists, Manual or Disabled, so they change nothing, except the two marked as
    # deploying the Guest Configuration prerequisites.
    mcsb = {
      policy_id                    = "/providers/Microsoft.Authorization/policySetDefinitions/1f3afdf9-d0c9-4c3d-847f-89da613e70a8"
      is_set                       = true
      display_name                 = "Microsoft cloud security benchmark"
      category                     = "Security Center"
      description                  = "Assigns the full MCSB initiative (audit-natured) for broad security compliance visibility; Microsoft maintains its ~240 member policies."
      effect_parameter             = null
      allowed_effects              = []
      default_effect               = null
      default_parameters           = {}
      required_parameters          = []
      default_enforce              = true
      identity_role_definition_ids = []
    }
    mcsb_v2 = {
      policy_id                    = "/providers/Microsoft.Authorization/policySetDefinitions/e3ec7e09-768c-4b64-882c-fcada3772047"
      is_set                       = true
      display_name                 = "Microsoft cloud security benchmark v2"
      category                     = "Security Center"
      description                  = "Assigns the MCSB v2 initiative (audit-natured, about 700 members) for compliance reporting against the second version of the benchmark."
      effect_parameter             = null
      allowed_effects              = []
      default_effect               = null
      default_parameters           = {}
      required_parameters          = []
      default_enforce              = true
      identity_role_definition_ids = []
    }
    cis_azure_3_0_0 = {
      policy_id                    = "/providers/Microsoft.Authorization/policySetDefinitions/470a962c-86a0-433b-803a-3c176b5ce79c"
      is_set                       = true
      display_name                 = "CIS Azure Foundations v3.0.0"
      category                     = "Regulatory Compliance"
      description                  = "Reports compliance with the CIS Microsoft Azure Foundations Benchmark v3.0.0 (audit only)."
      effect_parameter             = null
      allowed_effects              = []
      default_effect               = null
      default_parameters           = {}
      required_parameters          = []
      default_enforce              = true
      identity_role_definition_ids = []
    }
    nist_sp_800_53_r5_1_1 = {
      policy_id                    = "/providers/Microsoft.Authorization/policySetDefinitions/60205a79-6280-4e20-a147-e2011e09dc78"
      is_set                       = true
      display_name                 = "NIST SP 800-53 R5.1.1"
      category                     = "Regulatory Compliance"
      description                  = "Reports compliance with NIST SP 800-53 Release 5.1.1 (audit only; the older Rev. 5 initiative also deploys and modifies)."
      effect_parameter             = null
      allowed_effects              = []
      default_effect               = null
      default_parameters           = {}
      required_parameters          = []
      default_enforce              = true
      identity_role_definition_ids = []
    }
    pci_dss_4 = {
      policy_id                    = "/providers/Microsoft.Authorization/policySetDefinitions/c676748e-3af9-4e22-bc28-50feed564afb"
      is_set                       = true
      display_name                 = "PCI DSS v4"
      category                     = "Regulatory Compliance"
      description                  = "Reports compliance with PCI DSS v4 (audit only; the v4.0.1 initiative also deploys)."
      effect_parameter             = null
      allowed_effects              = []
      default_effect               = null
      default_parameters           = {}
      required_parameters          = []
      default_enforce              = true
      identity_role_definition_ids = []
    }
    ncsc_caf_3_2 = {
      policy_id                    = "/providers/Microsoft.Authorization/policySetDefinitions/6d220abf-cf6f-4b17-8f7e-0644c4cc84b4"
      is_set                       = true
      display_name                 = "NCSC Cyber Assurance Framework (CAF) v3.2"
      category                     = "Regulatory Compliance"
      description                  = "Reports compliance with the UK NCSC Cyber Assessment Framework v3.2 (audit only)."
      effect_parameter             = null
      allowed_effects              = []
      default_effect               = null
      default_parameters           = {}
      required_parameters          = []
      default_enforce              = true
      identity_role_definition_ids = []
    }
    cyber_essentials_3_1 = {
      policy_id                    = "/providers/Microsoft.Authorization/policySetDefinitions/b2f588d7-1ed5-47c7-977d-b93dff520c4c"
      is_set                       = true
      display_name                 = "Cyber Essentials v3.1"
      category                     = "Regulatory Compliance"
      description                  = "Reports compliance with the UK Cyber Essentials scheme v3.1 (audit only)."
      effect_parameter             = null
      allowed_effects              = []
      default_effect               = null
      default_parameters           = {}
      required_parameters          = []
      default_enforce              = true
      identity_role_definition_ids = []
    }
    uk_official_uk_nhs = {
      policy_id                    = "/providers/Microsoft.Authorization/policySetDefinitions/3937f550-eedd-4639-9c5e-294358be442e"
      is_set                       = true
      display_name                 = "UK OFFICIAL and UK NHS"
      category                     = "Regulatory Compliance"
      description                  = "Reports compliance with UK OFFICIAL and UK NHS. Four members deploy the Guest Configuration prerequisites to virtual machines (a system-assigned identity and the extension), so it starts in DoNotEnforce: set enforce = true to let it deploy them."
      effect_parameter             = null
      allowed_effects              = []
      default_effect               = null
      default_parameters           = {}
      required_parameters          = []
      default_enforce              = false
      identity_role_definition_ids = ["b24988ac-6180-42a0-ab88-20f7382dd24c"] # Contributor, per the Guest Configuration members' roleDefinitionIds
    }
    iso_27001_2013 = {
      policy_id                    = "/providers/Microsoft.Authorization/policySetDefinitions/89c6cddc-1c73-4ac1-b19c-54d1a15a42f2"
      is_set                       = true
      display_name                 = "ISO 27001:2013"
      category                     = "Regulatory Compliance"
      description                  = "Reports compliance with ISO 27001:2013. Four members deploy the Guest Configuration prerequisites to virtual machines (a system-assigned identity and the extension), so it starts in DoNotEnforce: set enforce = true to let it deploy them."
      effect_parameter             = null
      allowed_effects              = []
      default_effect               = null
      default_parameters           = {}
      required_parameters          = []
      default_enforce              = false
      identity_role_definition_ids = ["b24988ac-6180-42a0-ab88-20f7382dd24c"] # Contributor, per the Guest Configuration members' roleDefinitionIds
    }
  }
}
