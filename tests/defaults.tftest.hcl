# Tests for the module. The azurerm provider is mocked, so no credentials and no cloud calls:
#   terraform init -backend=false && terraform test
# command = apply is used where computed ids (definition ids, assignment ids) must be resolvable.

# Mocked computed ids must LOOK like real ARM ids: the provider parses referenced ids (a set
# definition validates its member definition ids, an exemption parses its assignment id), so the
# default random-string mocks would fail that parsing. Likewise an assignment identity's principal_id
# must be a GUID, since azurerm 5 checks the role assignment's principal_id is one.
mock_provider "azurerm" {
  mock_resource "azurerm_policy_definition" {
    defaults = {
      id = "/subscriptions/00000000-0000-0000-0000-000000000000/providers/Microsoft.Authorization/policyDefinitions/mock-definition"
    }
  }
  mock_resource "azurerm_policy_set_definition" {
    defaults = {
      id = "/subscriptions/00000000-0000-0000-0000-000000000000/providers/Microsoft.Authorization/policySetDefinitions/mock-set"
    }
  }
  mock_resource "azurerm_management_group_policy_set_definition" {
    defaults = {
      id = "/providers/Microsoft.Management/managementGroups/mock-mg/providers/Microsoft.Authorization/policySetDefinitions/mock-set"
    }
  }
  mock_resource "azurerm_subscription_policy_assignment" {
    defaults = {
      id       = "/subscriptions/00000000-0000-0000-0000-000000000000/providers/Microsoft.Authorization/policyAssignments/mock-assignment"
      identity = { principal_id = "11111111-1111-1111-1111-111111111111", tenant_id = "00000000-0000-0000-0000-000000000000" }
    }
  }
  mock_resource "azurerm_resource_group_policy_assignment" {
    defaults = {
      id       = "/subscriptions/00000000-0000-0000-0000-000000000000/resourceGroups/rg-mock/providers/Microsoft.Authorization/policyAssignments/mock-assignment"
      identity = { principal_id = "11111111-1111-1111-1111-111111111111", tenant_id = "00000000-0000-0000-0000-000000000000" }
    }
  }
  mock_resource "azurerm_management_group_policy_assignment" {
    defaults = {
      id       = "/providers/Microsoft.Management/managementGroups/mock-mg/providers/Microsoft.Authorization/policyAssignments/mock-assignment"
      identity = { principal_id = "11111111-1111-1111-1111-111111111111", tenant_id = "00000000-0000-0000-0000-000000000000" }
    }
  }
  mock_resource "azurerm_resource_policy_assignment" {
    defaults = {
      identity = { principal_id = "11111111-1111-1111-1111-111111111111", tenant_id = "00000000-0000-0000-0000-000000000000" }
    }
  }
}

variables {
  scope_id = "/subscriptions/00000000-0000-0000-0000-000000000000"
}

# Baseline defaults: hard guardrails carry Deny, curated parameters flow, and the require-tag pair
# roll out in DoNotEnforce (which the visibility check deliberately flags).
run "baseline_defaults" {
  command = apply

  variables {
    baseline_policies = {
      storage_deny_public_access = {}
      storage_minimum_tls        = {}
      require_tag_on_resources   = { parameters = { tagName = "CostCentre" } }
    }
  }

  expect_failures = [check.unenforced_assignments_are_visible]

  assert {
    condition     = length(azurerm_subscription_policy_assignment.this) == 3
    error_message = "All three baseline entries should land as subscription assignments."
  }

  assert {
    condition     = jsondecode(azurerm_subscription_policy_assignment.this["baseline|storage_deny_public_access"].parameters).effect.value == "Deny"
    error_message = "storage_deny_public_access should default to Deny."
  }

  assert {
    condition     = jsondecode(azurerm_subscription_policy_assignment.this["baseline|storage_minimum_tls"].parameters).minimumTlsVersion.value == "TLS1_2"
    error_message = "storage_minimum_tls should carry the curated TLS1_2 default parameter."
  }

  assert {
    condition     = azurerm_subscription_policy_assignment.this["baseline|require_tag_on_resources"].enforce == false
    error_message = "require_tag_on_resources should default to DoNotEnforce (audit-style rollout of a fixed-Deny policy)."
  }

  assert {
    condition     = startswith(azurerm_subscription_policy_assignment.this["baseline|storage_deny_public_access"].display_name, "[LibreDevOps]")
    error_message = "Baseline display names should carry the baseline prefix."
  }

  assert {
    condition     = length(azurerm_subscription_policy_assignment.this["baseline|storage_minimum_tls"].non_compliance_message) == 1
    error_message = "Baseline assignments should carry the templated non-compliance message."
  }
}

# Effect and enforce overrides flow through.
run "baseline_overrides" {
  command = apply

  variables {
    baseline_policies = {
      storage_secure_transfer  = { effect = "Audit" }
      require_tag_on_resources = { parameters = { tagName = "Owner" }, enforce = true }
    }
  }

  assert {
    condition     = jsondecode(azurerm_subscription_policy_assignment.this["baseline|storage_secure_transfer"].parameters).effect.value == "Audit"
    error_message = "An effect override should replace the curated default."
  }

  assert {
    condition     = azurerm_subscription_policy_assignment.this["baseline|require_tag_on_resources"].enforce == true
    error_message = "An enforce override should escalate the require-tag policy to enforced."
  }
}

# Scope routing: the scope string decides the assignment resource, and management group names longer
# than 24 characters fall back to a stable hash.
run "scope_routing" {
  command = apply

  variables {
    baseline_policies = {
      storage_deny_public_access = { scope_id = "/providers/Microsoft.Management/managementGroups/mg-platform" }
      keyvault_soft_delete       = { scope_id = "/subscriptions/00000000-0000-0000-0000-000000000000/resourceGroups/rg-ldo-uks-tst-001" }
      storage_secure_transfer    = {}
    }
  }

  assert {
    condition     = length(azurerm_management_group_policy_assignment.this) == 1 && length(azurerm_resource_group_policy_assignment.this) == 1 && length(azurerm_subscription_policy_assignment.this) == 1
    error_message = "Entries should route to the management group, resource group, and subscription resources by scope."
  }

  assert {
    condition     = azurerm_management_group_policy_assignment.this["baseline|storage_deny_public_access"].name == substr(sha1("storage_deny_public_access"), 0, 24)
    error_message = "A management-group assignment name longer than 24 characters should fall back to the stable hash."
  }

  assert {
    condition     = azurerm_resource_group_policy_assignment.this["baseline|keyvault_soft_delete"].name == "keyvault_soft_delete"
    error_message = "Resource-group assignment names should keep the bare catalog key."
  }
}

# An unknown catalog key fails the plan via the resource precondition.
run "rejects_unknown_catalog_key" {
  command = plan

  variables {
    baseline_policies = {
      not_a_real_policy = {}
    }
  }

  expect_failures = [azurerm_subscription_policy_assignment.this]
}

# Missing required parameters fail the plan via the resource precondition.
run "rejects_missing_required_parameters" {
  command = plan

  variables {
    baseline_policies = {
      allowed_locations = {}
    }
  }

  expect_failures = [azurerm_subscription_policy_assignment.this]
}

# An effect the definition does not accept fails the plan (fixed-effect entries accept no override).
run "rejects_invalid_effect" {
  command = plan

  variables {
    baseline_policies = {
      allowed_vm_skus = { effect = "Deny", parameters = { listOfAllowedSKUs = ["Standard_B2s"] } }
    }
  }

  expect_failures = [azurerm_subscription_policy_assignment.this]
}

# The engine chain: a custom definition, an initiative referencing it by key alongside a built-in, an
# assignment of that initiative, and an exemption pointing back at an engine assignment key.
run "custom_definition_initiative_assignment_exemption" {
  command = apply

  variables {
    policy_definitions = {
      approved-providers = {
        display_name = "Approved resource providers"
        mode         = "Indexed"
        policy_rule = {
          if = {
            not = {
              value = "[first(split(field('type'), '/'))]"
              in    = "[parameters('approvedProviders')]"
            }
          }
          then = { effect = "[parameters('effect')]" }
        }
        parameters = {
          approvedProviders = { type = "Array" }
          effect = {
            type          = "String"
            allowedValues = ["Audit", "Deny", "Disabled"]
            defaultValue  = "Audit"
          }
        }
      }
    }

    policy_set_definitions = {
      governance-baseline = {
        display_name = "Governance baseline"
        policy_definition_references = [
          { definition_key = "approved-providers", parameter_values = { approvedProviders = { value = ["Microsoft.Storage"] } } },
          { policy_definition_id = "/providers/Microsoft.Authorization/policyDefinitions/a451c1ef-c6ca-483d-87ed-f49761e3ffb5" },
        ]
      }
    }

    policy_assignments = {
      governance = {
        set_definition_key = "governance-baseline"
        display_name       = "Governance baseline"
      }
    }

    policy_exemptions = {
      break-glass = {
        assignment_key     = "governance"
        exemption_category = "Mitigated"
        description        = "Compensating control documented in the risk register."
      }
    }
  }

  assert {
    condition     = azurerm_policy_definition.this["approved-providers"].policy_type == "Custom"
    error_message = "The custom definition should be created as Custom."
  }

  assert {
    condition     = length(azurerm_policy_set_definition.this["governance-baseline"].policy_definition_reference) == 2
    error_message = "The initiative should reference the custom definition and the built-in."
  }

  assert {
    condition     = length(azurerm_subscription_policy_assignment.this) == 1 && length(azurerm_subscription_policy_exemption.this) == 1
    error_message = "The initiative assignment and the exemption should be created at subscription scope."
  }
}

# An exemption can target a baseline entry by key, and it lands at the exemption's own scope.
run "exemption_targets_baseline_key" {
  command = apply

  variables {
    baseline_policies = {
      storage_deny_public_access = {}
    }
    policy_exemptions = {
      legacy-rg = {
        baseline_key       = "storage_deny_public_access"
        scope_id           = "/subscriptions/00000000-0000-0000-0000-000000000000/resourceGroups/rg-legacy"
        exemption_category = "Waiver"
        expires_on         = "2027-01-01T00:00:00Z"
        description        = "Legacy static websites; remediation tracked."
      }
    }
  }

  assert {
    condition     = length(azurerm_resource_group_policy_exemption.this) == 1
    error_message = "The exemption should land on the resource-group exemption resource."
  }
}

# Identity-bearing baseline entry: the Modify policy gets a system-assigned identity and the module
# grants the definition's required role at the assignment scope.
run "identity_and_role_grant" {
  command = apply

  variables {
    location = "uksouth"
    baseline_policies = {
      inherit_tag_from_rg = { parameters = { tagName = "CostCentre" } }
    }
  }

  assert {
    condition     = azurerm_subscription_policy_assignment.this["baseline|inherit_tag_from_rg"].identity[0].type == "SystemAssigned"
    error_message = "The Modify policy assignment should carry a system-assigned identity."
  }

  assert {
    condition     = azurerm_subscription_policy_assignment.this["baseline|inherit_tag_from_rg"].location == "uksouth"
    error_message = "The identity-bearing assignment should be stamped with the module location."
  }

  assert {
    condition     = azurerm_role_assignment.policy_identity["baseline|inherit_tag_from_rg|b24988ac-6180-42a0-ab88-20f7382dd24c"].role_definition_id == "/providers/Microsoft.Authorization/roleDefinitions/b24988ac-6180-42a0-ab88-20f7382dd24c"
    error_message = "The identity should be granted the Contributor role the definition's roleDefinitionIds require."
  }
}

# NSP guardrails: with approved perimeters, all three custom policies are created and assigned; the
# membership assignments carry the approved ids and the access-mode policy defaults to Audit.
run "nsp_guardrails_full" {
  command = apply

  variables {
    nsp_guardrails = {
      approved_perimeter_ids = ["/subscriptions/00000000-0000-0000-0000-000000000000/resourceGroups/rg-net/providers/Microsoft.Network/networkSecurityPerimeters/nsp-approved"]
    }
  }

  assert {
    condition     = length(azurerm_policy_definition.this) == 3
    error_message = "The access-mode, storage-membership, and keyvault-membership definitions should all be created."
  }

  assert {
    condition     = length(azurerm_subscription_policy_assignment.this) == 3
    error_message = "All three NSP guardrails should be assigned at the module scope."
  }

  assert {
    condition     = jsondecode(azurerm_subscription_policy_assignment.this["nsp|nsp-association-access-mode"].parameters).effect.value == "Audit"
    error_message = "The access-mode guardrail should default to Audit (Learning is the sanctioned onboarding step)."
  }

  assert {
    condition     = contains(jsondecode(azurerm_subscription_policy_assignment.this["nsp|nsp-storage-perimeter-membership"].parameters).approvedPerimeterIds.value, "/subscriptions/00000000-0000-0000-0000-000000000000/resourceGroups/rg-net/providers/Microsoft.Network/networkSecurityPerimeters/nsp-approved")
    error_message = "The membership assignment should carry the approved perimeter ids."
  }
}

# Without approved perimeters, only the access-mode guardrail exists; the effect override flows.
run "nsp_access_mode_only_with_deny" {
  command = apply

  variables {
    nsp_guardrails = {
      access_mode_effect = "Deny"
    }
  }

  assert {
    condition     = length(azurerm_policy_definition.this) == 1 && length(azurerm_subscription_policy_assignment.this) == 1
    error_message = "Only the access-mode guardrail should be created without approved_perimeter_ids."
  }

  assert {
    condition     = jsondecode(azurerm_subscription_policy_assignment.this["nsp|nsp-association-access-mode"].parameters).effect.value == "Deny"
    error_message = "access_mode_effect = Deny should flow through to the assignment."
  }
}

# require_association_for narrows the membership policies to one resource type.
run "nsp_membership_narrowed" {
  command = apply

  variables {
    nsp_guardrails = {
      approved_perimeter_ids  = ["/subscriptions/00000000-0000-0000-0000-000000000000/resourceGroups/rg-net/providers/Microsoft.Network/networkSecurityPerimeters/nsp-approved"]
      require_association_for = ["storage_account"]
    }
  }

  assert {
    condition     = length(azurerm_policy_definition.this) == 2 && can(azurerm_policy_definition.this["nsp-storage-perimeter-membership"])
    error_message = "Only the access-mode and storage-membership policies should be created."
  }
}

# Identity without a location fails the plan via the precondition.
run "rejects_identity_without_location" {
  command = plan

  variables {
    baseline_policies = {
      inherit_tag_from_rg = { parameters = { tagName = "CostCentre" } }
    }
  }

  expect_failures = [azurerm_subscription_policy_assignment.this]
}

# The resource group lock guardrail: one definition, two DINE assignments with identities, and the
# User Access Administrator grants created THROUGH the engine, so they exist only with the
# guardrail itself.
run "rg_lock_guardrails_defaults" {
  command = apply

  variables {
    location           = "uksouth"
    rg_lock_guardrails = {}
  }

  assert {
    condition     = contains(keys(azurerm_policy_definition.this), "rg-lock-by-tag")
    error_message = "The lock-by-tag definition should be created."
  }

  assert {
    condition     = length([for k in keys(azurerm_subscription_policy_assignment.this) : k if startswith(k, "rglock|")]) == 2
    error_message = "Both the ReadOnly and CanNotDelete assignments should exist."
  }

  assert {
    condition     = jsondecode(azurerm_subscription_policy_assignment.this["rglock|readonly"].parameters).lockLevel.value == "ReadOnly" && jsondecode(azurerm_subscription_policy_assignment.this["rglock|readonly"].parameters).tagValues.value[0] == "Critical"
    error_message = "The ReadOnly assignment should target BusinessLevel = Critical."
  }

  assert {
    condition     = jsondecode(azurerm_subscription_policy_assignment.this["rglock|cannotdelete"].parameters).lockLevel.value == "CanNotDelete" && jsondecode(azurerm_subscription_policy_assignment.this["rglock|cannotdelete"].parameters).tagValues.value[0] == "Production"
    error_message = "The CanNotDelete assignment should target BusinessLevel = Production."
  }

  assert {
    condition     = jsondecode(azurerm_subscription_policy_assignment.this["rglock|readonly"].parameters).effect.value == "DeployIfNotExists"
    error_message = "The effect should default to DeployIfNotExists."
  }

  assert {
    condition     = azurerm_subscription_policy_assignment.this["rglock|readonly"].identity[0].type == "SystemAssigned"
    error_message = "The assignments should carry a system-assigned identity."
  }

  assert {
    condition     = length(azurerm_role_assignment.policy_identity) == 2
    error_message = "The User Access Administrator grant should exist for each lock assignment, and only alongside it."
  }
}

# Overrides: custom tag semantics, an audit-only rollout, and dropping the CanNotDelete half.
run "rg_lock_guardrails_overridden" {
  command = apply

  variables {
    location = "uksouth"
    rg_lock_guardrails = {
      tag_name                = "BusinessCriticality"
      readonly_tag_values     = ["Mission-Critical", "Critical"]
      cannotdelete_tag_values = []
      effect                  = "AuditIfNotExists"
    }
  }

  assert {
    condition     = length([for k in keys(azurerm_subscription_policy_assignment.this) : k if startswith(k, "rglock|")]) == 1
    error_message = "Emptying cannotdelete_tag_values should drop that assignment."
  }

  assert {
    condition     = jsondecode(azurerm_subscription_policy_assignment.this["rglock|readonly"].parameters).tagName.value == "BusinessCriticality"
    error_message = "The tag name override should flow through."
  }

  assert {
    condition     = jsondecode(azurerm_subscription_policy_assignment.this["rglock|readonly"].parameters).effect.value == "AuditIfNotExists"
    error_message = "The effect override should flow through."
  }
}

# Off by default: no definition, no assignments, and critically NO standing role grants. The
# empty module call legitimately trips the creates_something warning; that is the point.
run "rg_lock_guardrails_off_means_no_grants" {
  command = apply

  expect_failures = [check.creates_something]

  assert {
    condition     = !contains(keys(azurerm_policy_definition.this), "rg-lock-by-tag")
    error_message = "No lock definition should exist without opting in."
  }

  assert {
    condition     = length(azurerm_role_assignment.policy_identity) == 0
    error_message = "No User Access Administrator grant should exist when the guardrail is off."
  }
}

# The cherry-picked governance guardrails: approved principal roles and NSG hygiene, audit-first.
run "governance_guardrails" {
  command = apply

  variables {
    rbac_guardrails = {
      approved_role_definition_ids = ["b24988ac-6180-42a0-ab88-20f7382dd24c"]
      principal_types              = ["ServicePrincipal", "User"]
    }
    nsg_guardrails = {
      effect = "Deny"
    }
  }

  assert {
    condition     = contains(keys(azurerm_policy_definition.this), "rbac-approved-principal-roles") && contains(keys(azurerm_policy_definition.this), "nsg-permissive-inbound-rule")
    error_message = "Both governance definitions should be created."
  }

  assert {
    condition     = jsondecode(azurerm_subscription_policy_assignment.this["rbac|rbac-approved-principal-roles"].parameters).approvedRoleDefinitionIds.value[0] == "/providers/Microsoft.Authorization/roleDefinitions/b24988ac-6180-42a0-ab88-20f7382dd24c"
    error_message = "Bare role GUIDs should expand to full definition ids."
  }

  assert {
    condition     = jsondecode(azurerm_subscription_policy_assignment.this["rbac|rbac-approved-principal-roles"].parameters).effect.value == "Audit"
    error_message = "RBAC governance should default to Audit."
  }

  assert {
    condition     = jsondecode(azurerm_subscription_policy_assignment.this["nsghygiene|nsg-permissive-inbound-rule"].parameters).effect.value == "Deny"
    error_message = "The NSG effect override should flow through."
  }
}

# RBAC guardrails without an approved list create nothing (the list is the policy).
run "rbac_guardrails_need_a_list" {
  command = apply

  variables {
    rbac_guardrails = {}
    nsg_guardrails  = {}
  }

  assert {
    condition     = !contains(keys(azurerm_policy_definition.this), "rbac-approved-principal-roles")
    error_message = "No approved list, no RBAC definition."
  }

  assert {
    condition     = contains(keys(azurerm_policy_definition.this), "nsg-permissive-inbound-rule")
    error_message = "The NSG hygiene guardrail should still exist."
  }
}

# Branding and contact email flow into every module-authored assignment message; null branding
# leaves display names bare.
run "branding_and_contact_email" {
  command = apply

  variables {
    platform_contact_email = "platform@libredevops.org"
    nsg_guardrails         = {}
  }

  assert {
    condition     = startswith(azurerm_subscription_policy_assignment.this["nsghygiene|nsg-permissive-inbound-rule"].display_name, "[LibreDevOps]")
    error_message = "The default branding should prefix authored display names."
  }

  assert {
    condition     = endswith(azurerm_subscription_policy_assignment.this["nsghygiene|nsg-permissive-inbound-rule"].non_compliance_message[0].content, "Please contact platform@libredevops.org for more info.")
    error_message = "The contact sentence should be appended when the email is set."
  }

  assert {
    condition     = strcontains(azurerm_subscription_policy_assignment.this["nsghygiene|nsg-permissive-inbound-rule"].non_compliance_message[0].content, "You have tried to do an action that is blocked. You cannot do this:")
    error_message = "The default message should carry the blocked-action phrasing."
  }
}

run "branding_can_be_null" {
  command = apply

  variables {
    baseline_display_name_prefix = null
    nsg_guardrails               = {}
  }

  assert {
    condition     = startswith(azurerm_subscription_policy_assignment.this["nsghygiene|nsg-permissive-inbound-rule"].display_name, "NSG rules")
    error_message = "Null branding should leave display names bare."
  }

  assert {
    condition     = !strcontains(azurerm_subscription_policy_assignment.this["nsghygiene|nsg-permissive-inbound-rule"].non_compliance_message[0].content, "Please contact")
    error_message = "No contact sentence should be appended without an email."
  }
}

# ---------- 5.0.0: the policy library ----------

# Every JSON file under the library folder is created with no map entry. A member addressed by an id
# from another management group resolves to the library definition of that name, a built-in keeps its
# id and its pinned version, an unknown custom id passes through, and the metadata Azure stamps itself
# is dropped from an exported file.
run "library_loads_definitions_and_initiatives" {
  command = apply

  variables {
    policy_library_path = "./tests/fixtures/library"
    policy_assignments = {
      network = {
        set_definition_key = "network-guardrails"
        parameters         = { effect = "Deny" }
      }
    }
  }

  assert {
    condition     = toset(keys(azurerm_policy_definition.this)) == toset(["deny-basic-public-ip", "audit-untagged-resource-groups"])
    error_message = "Both library definitions should be created, keyed by their name property."
  }

  assert {
    condition     = azurerm_policy_definition.this["deny-basic-public-ip"].mode == "Indexed" && jsondecode(azurerm_policy_definition.this["deny-basic-public-ip"].parameters).effect.defaultValue == "Deny"
    error_message = "A library definition should keep its mode and parameters."
  }

  assert {
    condition     = jsondecode(azurerm_policy_definition.this["audit-untagged-resource-groups"].metadata) == { category = "Tags" }
    error_message = "createdBy, createdOn, updatedBy and updatedOn should be dropped from an exported definition's metadata."
  }

  assert {
    condition     = [for r in azurerm_policy_set_definition.this["network-guardrails"].policy_definition_reference : r.reference_id] == ["nic-no-public-ip", "deny-basic-public-ip", "external"]
    error_message = "The library initiative should keep its members in order."
  }

  assert {
    condition     = azurerm_policy_set_definition.this["network-guardrails"].policy_definition_reference[0].policy_definition_id == "/providers/Microsoft.Authorization/policyDefinitions/83a86a26-fd1f-447c-b59d-e51f44264114" && azurerm_policy_set_definition.this["network-guardrails"].policy_definition_reference[0].version == "1.*.*"
    error_message = "A built-in member should keep its id and its definitionVersion."
  }

  assert {
    condition     = azurerm_policy_set_definition.this["network-guardrails"].policy_definition_reference[1].policy_definition_id == azurerm_policy_definition.this["deny-basic-public-ip"].id
    error_message = "A member whose id ends in a library definition's name should point at that definition."
  }

  assert {
    condition     = azurerm_policy_set_definition.this["network-guardrails"].policy_definition_reference[2].policy_definition_id == "/providers/Microsoft.Management/managementGroups/contoso/providers/Microsoft.Authorization/policyDefinitions/defined-elsewhere"
    error_message = "A member naming no definition of this module call should keep its id as written."
  }

  assert {
    condition     = [for g in azurerm_policy_set_definition.this["network-guardrails"].policy_definition_group : g.name] == ["network"] && azurerm_policy_set_definition.this["network-guardrails"].policy_definition_reference[1].policy_group_names == toset(["network"])
    error_message = "Groups and group names should carry over."
  }

  assert {
    condition     = azurerm_subscription_policy_assignment.this["custom|network"].policy_definition_id == azurerm_policy_set_definition.this["network-guardrails"].id
    error_message = "set_definition_key should reach a library initiative."
  }

  assert {
    condition     = output.policy_library.definitions["audit-untagged-resource-groups"] == "definitions/exported/portal-export.json" && output.policy_library.initiatives["network-guardrails"] == "initiatives/network-guardrails.json"
    error_message = "The policy_library output should list each key with the file it came from."
  }
}

# policy_library_include creates the initiatives it names, and the library definitions they are made
# of, and leaves the rest of the folder alone.
run "library_include_takes_an_initiative_and_its_definitions" {
  command = plan

  variables {
    policy_library_path    = "./tests/fixtures/library"
    policy_library_include = ["network-guardrails"]
  }

  assert {
    condition     = toset(keys(azurerm_policy_definition.this)) == toset(["deny-basic-public-ip"]) && length(azurerm_policy_set_definition.this) == 1
    error_message = "Only the named initiative and the library definition it refers to should be created."
  }
}

run "library_include_takes_a_definition_alone" {
  command = plan

  variables {
    policy_library_path    = "./tests/fixtures/library"
    policy_library_include = ["audit-untagged-resource-groups"]
  }

  assert {
    condition     = toset(keys(azurerm_policy_definition.this)) == toset(["audit-untagged-resource-groups"]) && length(azurerm_policy_set_definition.this) == 0
    error_message = "Only the named definition should be created."
  }
}

run "library_include_of_nothing_creates_nothing" {
  command = plan

  variables {
    policy_library_path    = "./tests/fixtures/library"
    policy_library_include = []
  }

  assert {
    condition     = length(azurerm_policy_definition.this) == 0 && length(azurerm_policy_set_definition.this) == 0
    error_message = "An empty set should create nothing from the folder."
  }
}

run "rejects_a_name_the_library_does_not_have" {
  command = plan

  variables {
    policy_library_path    = "./tests/fixtures/library"
    policy_library_include = ["network-guardrail"]
  }

  expect_failures = [terraform_data.library_guard]
}

# definition_management_group_id puts the library at a management group, so the initiative moves to
# the management group resource.
run "library_at_management_group" {
  command = plan

  variables {
    policy_library_path            = "./tests/fixtures/library"
    policy_library_name_suffix     = "-dev"
    definition_management_group_id = "/providers/Microsoft.Management/managementGroups/platform"
  }

  assert {
    condition     = azurerm_policy_definition.this["deny-basic-public-ip"].name == "deny-basic-public-ip-dev" && azurerm_management_group_policy_set_definition.this["network-guardrails"].name == "network-guardrails-dev"
    error_message = "policy_library_name_suffix should reach the Azure names, the keys staying the file names."
  }

  assert {
    condition     = azurerm_policy_definition.this["deny-basic-public-ip"].management_group_id == "/providers/Microsoft.Management/managementGroups/platform"
    error_message = "Library definitions should be created at definition_management_group_id."
  }

  assert {
    condition     = length(azurerm_policy_set_definition.this) == 0 && length(azurerm_management_group_policy_set_definition.this) == 1
    error_message = "A library initiative at a management group should use the management group resource."
  }
}

# The guard names files that are not JSON, not a definition or initiative, or share a name, before
# anything is created. A member with no definition of its own is not reached: the guard fails first.
run "library_rejects_broken_files" {
  command = plan

  variables {
    policy_library_path = "./tests/fixtures/library-broken"
  }

  expect_failures = [terraform_data.library_guard]
}

run "library_rejects_a_folder_without_json" {
  command = plan

  variables {
    policy_library_path = "./tests/fixtures/library-empty"
    baseline_policies   = { storage_secure_transfer = {} }
  }

  expect_failures = [terraform_data.library_guard]
}

run "library_names_cannot_collide" {
  command = plan

  variables {
    policy_library_path = "./tests/fixtures/library"
    policy_definitions = {
      deny-basic-public-ip = {
        display_name = "Same key as a library file"
        policy_rule  = { if = { field = "type", equals = "Microsoft.Network/publicIPAddresses" }, then = { effect = "audit" } }
      }
    }
  }

  expect_failures = [terraform_data.library_guard]
}

# ---------- 5.0.0: unknown attributes fail ----------

# A misspelt attribute used to be ignored without a word; now each input names it, nested ones too.
run "rejects_unknown_attributes" {
  command = plan

  variables {
    location = "uksouth"
    baseline_policies = {
      storage_secure_transfer = { enforced = false }
    }
    policy_set_definitions = {
      set = {
        display_name = "Set"
        policy_definition_references = [
          { policy_definition_id = "/providers/Microsoft.Authorization/policyDefinitions/83a86a26-fd1f-447c-b59d-e51f44264114", parameters = {} },
        ]
      }
    }
    policy_assignments = {
      modify = {
        policy_definition_id = "/providers/Microsoft.Authorization/policyDefinitions/cd3aa116-8754-49c9-a813-ad46512ece54"
        identity             = { type = "UserAssigned", identity_id = "/subscriptions/x" }
      }
    }
    nsg_guardrails = { efect = "Deny" }
  }

  expect_failures = [var.baseline_policies, var.policy_set_definitions, var.policy_assignments, var.nsg_guardrails]
}

# ---------- 5.0.0: catalogue ----------

run "rejects_retired_activity_log_profile" {
  command = plan

  variables {
    baseline_policies = { activity_log_profile = {} }
  }

  expect_failures = [azurerm_subscription_policy_assignment.this]
}

# The Activity Log entry deploys a diagnostic setting, so it needs a workspace, an identity and both
# monitoring roles.
run "activity_log_to_workspace" {
  command = apply

  variables {
    location = "uksouth"
    baseline_policies = {
      activity_log_to_workspace = {
        parameters = { logAnalytics = "/subscriptions/00000000-0000-0000-0000-000000000000/resourceGroups/rg-logs/providers/Microsoft.OperationalInsights/workspaces/law-platform" }
      }
    }
  }

  assert {
    condition     = jsondecode(azurerm_subscription_policy_assignment.this["baseline|activity_log_to_workspace"].parameters).effect.value == "DeployIfNotExists"
    error_message = "The Activity Log entry should deploy by default."
  }

  assert {
    condition     = toset([for k, r in azurerm_role_assignment.policy_identity : r.role_definition_id]) == toset(["/providers/Microsoft.Authorization/roleDefinitions/749f88d5-cbae-40b8-bcfc-e573ddc772fa", "/providers/Microsoft.Authorization/roleDefinitions/92aaf0da-9dab-42b6-94a3-d43ce8d16293"])
    error_message = "The identity should get Monitoring Contributor and Log Analytics Contributor."
  }
}

# Compliance packs: the audit-only ones carry no identity; UK OFFICIAL deploys Guest Configuration
# prerequisites, so it has an identity with Contributor and starts in DoNotEnforce.
run "compliance_packs" {
  command = apply

  variables {
    location = "uksouth"
    baseline_policies = {
      cis_azure_3_0_0    = {}
      ncsc_caf_3_2       = {}
      uk_official_uk_nhs = {}
    }
  }

  expect_failures = [check.unenforced_assignments_are_visible]

  assert {
    condition     = length(azurerm_subscription_policy_assignment.this["baseline|cis_azure_3_0_0"].identity) == 0 && azurerm_subscription_policy_assignment.this["baseline|cis_azure_3_0_0"].enforce
    error_message = "An audit-only pack should be enforced and carry no identity."
  }

  assert {
    condition     = !azurerm_subscription_policy_assignment.this["baseline|uk_official_uk_nhs"].enforce && azurerm_subscription_policy_assignment.this["baseline|uk_official_uk_nhs"].identity[0].type == "SystemAssigned"
    error_message = "UK OFFICIAL should start in DoNotEnforce with a system-assigned identity."
  }

  assert {
    condition     = keys(azurerm_role_assignment.policy_identity) == ["baseline|uk_official_uk_nhs|b24988ac-6180-42a0-ab88-20f7382dd24c"]
    error_message = "Only UK OFFICIAL's identity should be granted Contributor."
  }
}

# ---------- 5.0.0: the rest ----------

# Guardrail packs follow definition_management_group_id, and timeouts reach every resource.
run "packs_at_management_group_with_timeouts" {
  command = plan

  variables {
    definition_management_group_id = "/providers/Microsoft.Management/managementGroups/platform"
    nsg_guardrails                 = {}
    timeouts                       = { create = "45m" }
  }

  assert {
    condition     = azurerm_policy_definition.this["nsg-permissive-inbound-rule"].management_group_id == "/providers/Microsoft.Management/managementGroups/platform"
    error_message = "A guardrail pack's definition should be created at definition_management_group_id."
  }

  assert {
    condition     = azurerm_policy_definition.this["nsg-permissive-inbound-rule"].timeouts.create == "45m"
    error_message = "The timeouts should reach the resources."
  }
}

run "rejects_a_malformed_management_group_id" {
  command = plan

  variables {
    definition_management_group_id = "platform"
    nsg_guardrails                 = {}
  }

  expect_failures = [var.definition_management_group_id]
}

# An override can target chosen members of an initiative by reference id.
run "override_selector_kind" {
  command = plan

  variables {
    policy_assignments = {
      mcsb = {
        policy_definition_id = "/providers/Microsoft.Authorization/policySetDefinitions/1f3afdf9-d0c9-4c3d-847f-89da613e70a8"
        overrides = [{
          value     = "Disabled"
          selectors = [{ kind = "policyDefinitionReferenceId", in = ["identityEnableMFAForWritePermissionsMonitoring"] }]
        }]
      }
    }
  }

  assert {
    condition     = azurerm_subscription_policy_assignment.this["custom|mcsb"].overrides[0].selectors[0].kind == "policyDefinitionReferenceId"
    error_message = "An override selector's kind should reach the assignment."
  }
}

# The complete example's own library loads, and its initiative's library member resolves.
run "example_library_loads" {
  command = apply

  variables {
    policy_library_path = "./examples/complete/library"
  }

  assert {
    condition     = azurerm_policy_set_definition.this["tagging"].policy_definition_reference[1].policy_definition_id == azurerm_policy_definition.this["tag-value-allowed"].id
    error_message = "The example initiative's placeholder member should resolve to the library definition."
  }
}

# The two deploying initiatives: diagnostics takes the effect and a workspace, and both carry an
# identity granted the roles their members list.
run "deploy_initiatives" {
  command = apply

  variables {
    location = "uksouth"
    baseline_policies = {
      diagnostics_to_workspace = {
        effect     = "AuditIfNotExists"
        parameters = { logAnalytics = "/subscriptions/00000000-0000-0000-0000-000000000000/resourceGroups/rg-logs/providers/Microsoft.OperationalInsights/workspaces/law-platform" }
      }
      defender_plans = {}
    }
  }

  assert {
    condition     = jsondecode(azurerm_subscription_policy_assignment.this["baseline|diagnostics_to_workspace"].parameters).effect.value == "AuditIfNotExists"
    error_message = "The diagnostics initiative should take the effect override."
  }

  assert {
    condition     = length(azurerm_role_assignment.policy_identity) == 3
    error_message = "Log Analytics Contributor for diagnostics, and both Defender roles, should be granted."
  }
}

# ---------- 5.1.0: remediation tasks ----------

# An initiative assigned at a management group remediates one member there, named after the
# assignment and the key, against the assignment it belongs to.
run "remediation_of_an_initiative_member_at_management_group" {
  command = apply

  variables {
    location = "uksouth"
    policy_assignments = {
      mde = {
        scope_id                     = "/providers/Microsoft.Management/managementGroups/platform"
        policy_definition_id         = "/providers/Microsoft.Authorization/policySetDefinitions/0a1b2c3d-0000-4000-8000-000000000001"
        identity                     = { type = "SystemAssigned" }
        identity_role_definition_ids = ["b24988ac-6180-42a0-ab88-20f7382dd24c"]
        parameters                   = { effect = "DeployIfNotExists" }
        remediations = {
          windows-vms = { policy_definition_reference_id = "deploy-mde-windows-vms" }
        }
      }
    }
  }

  assert {
    condition     = azurerm_management_group_policy_remediation.this["mde|windows-vms"].name == "mde-windows-vms"
    error_message = "The remediation should be named after the assignment and its key."
  }

  assert {
    condition     = azurerm_management_group_policy_remediation.this["mde|windows-vms"].management_group_id == "/providers/Microsoft.Management/managementGroups/platform"
    error_message = "The remediation should run at the assignment's management group."
  }

  assert {
    condition     = azurerm_management_group_policy_remediation.this["mde|windows-vms"].policy_assignment_id == azurerm_management_group_policy_assignment.this["custom|mde"].id
    error_message = "The remediation should belong to its assignment."
  }

  assert {
    condition     = azurerm_management_group_policy_remediation.this["mde|windows-vms"].policy_definition_reference_id == "deploy-mde-windows-vms"
    error_message = "The remediation should name the initiative member it remediates."
  }

  assert {
    condition     = output.remediation_ids["mde|windows-vms"] == azurerm_management_group_policy_remediation.this["mde|windows-vms"].id
    error_message = "remediation_ids should be keyed by assignment key and remediation key."
  }
}

# At a subscription a remediation takes every setting, including resource_discovery_mode; one given
# nothing leaves each to Azure's default.
run "remediation_at_subscription_takes_every_setting" {
  command = plan

  variables {
    location = "uksouth"
    policy_set_definitions = {
      mde = {
        display_name = "MDE"
        policy_definition_references = [
          { policy_definition_id = "/providers/Microsoft.Authorization/policyDefinitions/1ec9c2c2-6d64-656d-6465-3ec3309b8579", reference_id = "deploy-mde-windows-vms" },
          { policy_definition_id = "/providers/Microsoft.Authorization/policyDefinitions/d30025d0-6d64-656d-6465-67688881b632", reference_id = "deploy-mde-linux-vms" },
        ]
      }
    }
    policy_assignments = {
      mde = {
        set_definition_key = "mde"
        identity           = { type = "SystemAssigned" }
        remediations = {
          windows-vms = {
            policy_definition_reference_id = "deploy-mde-windows-vms"
            location_filters               = ["uksouth", "ukwest"]
            failure_percentage             = 0.1
            parallel_deployments           = 5
            resource_count                 = 500
            resource_discovery_mode        = "ReEvaluateCompliance"
          }
          linux-vms = { policy_definition_reference_id = "deploy-mde-linux-vms" }
        }
      }
    }
  }

  assert {
    condition = (
      azurerm_subscription_policy_remediation.this["mde|windows-vms"].subscription_id == "/subscriptions/00000000-0000-0000-0000-000000000000" &&
      azurerm_subscription_policy_remediation.this["mde|windows-vms"].location_filters == tolist(["uksouth", "ukwest"]) &&
      azurerm_subscription_policy_remediation.this["mde|windows-vms"].failure_percentage == 0.1 &&
      azurerm_subscription_policy_remediation.this["mde|windows-vms"].parallel_deployments == 5 &&
      azurerm_subscription_policy_remediation.this["mde|windows-vms"].resource_count == 500 &&
      azurerm_subscription_policy_remediation.this["mde|windows-vms"].resource_discovery_mode == "ReEvaluateCompliance"
    )
    error_message = "Every setting should reach the subscription remediation."
  }

  assert {
    condition = (
      azurerm_subscription_policy_remediation.this["mde|linux-vms"].name == "mde-linux-vms" &&
      azurerm_subscription_policy_remediation.this["mde|linux-vms"].location_filters == null &&
      azurerm_subscription_policy_remediation.this["mde|linux-vms"].failure_percentage == null &&
      azurerm_subscription_policy_remediation.this["mde|linux-vms"].parallel_deployments == null &&
      azurerm_subscription_policy_remediation.this["mde|linux-vms"].resource_count == null &&
      azurerm_subscription_policy_remediation.this["mde|linux-vms"].resource_discovery_mode == null
    )
    error_message = "A remediation given nothing should leave every setting to Azure."
  }

  assert {
    condition     = length(azurerm_management_group_policy_remediation.this) == 0 && length(azurerm_resource_group_policy_remediation.this) == 0
    error_message = "A subscription assignment's remediations should land on the subscription resource only."
  }
}

# A single definition takes no reference id; at a resource group the remediation lands on that
# resource. The default name is made to fit: anything but letters, digits, '.', '_' and '-' becomes a
# hyphen, and past 64 characters it keeps 55 and a stable hash. An explicit name is used as given.
run "remediation_names_and_resource_group_scope" {
  command = plan

  variables {
    location = "uksouth"
    policy_assignments = {
      inherit-cost-centre = {
        scope_id             = "/subscriptions/00000000-0000-0000-0000-000000000000/resourceGroups/rg-apps"
        policy_definition_id = "/providers/Microsoft.Authorization/policyDefinitions/cd3aa116-8754-49c9-a813-ad46512ece54"
        identity             = { type = "SystemAssigned" }
        remediations = {
          "existing resources, first pass"                                         = {}
          "a-key-long-enough-to-take-the-name-past-sixty-four-characters-in-total" = {}
          named                                                                    = { name = "tags.backfill_2026" }
        }
      }
    }
  }

  assert {
    condition     = azurerm_resource_group_policy_remediation.this["inherit-cost-centre|existing resources, first pass"].name == "inherit-cost-centre-existing-resources--first-pass"
    error_message = "Spaces and commas in the key should become hyphens in the name."
  }

  assert {
    condition     = azurerm_resource_group_policy_remediation.this["inherit-cost-centre|a-key-long-enough-to-take-the-name-past-sixty-four-characters-in-total"].name == "inherit-cost-centre-a-key-long-enough-to-take-the-name--d769e14b"
    error_message = "A name past 64 characters should keep its first 55 and a hash."
  }

  assert {
    condition     = azurerm_resource_group_policy_remediation.this["inherit-cost-centre|named"].name == "tags.backfill_2026"
    error_message = "An explicit name should be used as given."
  }

  assert {
    condition     = azurerm_resource_group_policy_remediation.this["inherit-cost-centre|named"].resource_group_id == "/subscriptions/00000000-0000-0000-0000-000000000000/resourceGroups/rg-apps"
    error_message = "The remediation should run at the assignment's resource group."
  }
}

# Azure takes no resource_discovery_mode at management group scope, so the plan says so rather than
# the apply failing.
run "rejects_discovery_mode_at_management_group" {
  command = plan

  variables {
    location = "uksouth"
    policy_assignments = {
      mde = {
        scope_id             = "/providers/Microsoft.Management/managementGroups/platform"
        policy_definition_id = "/providers/Microsoft.Authorization/policySetDefinitions/0a1b2c3d-0000-4000-8000-000000000001"
        identity             = { type = "SystemAssigned" }
        remediations = {
          windows-vms = { policy_definition_reference_id = "deploy-mde-windows-vms", resource_discovery_mode = "ReEvaluateCompliance" }
        }
      }
    }
  }

  expect_failures = [azurerm_management_group_policy_remediation.this]
}

# An initiative's remediation needs the member's reference id, and a definition's takes none.
run "rejects_a_reference_id_that_does_not_fit_the_assignment" {
  command = plan

  variables {
    location = "uksouth"
    policy_assignments = {
      initiative = {
        policy_definition_id = "/providers/Microsoft.Authorization/policySetDefinitions/0a1b2c3d-0000-4000-8000-000000000001"
        identity             = { type = "SystemAssigned" }
        remediations         = { all = {} }
      }
      definition = {
        policy_definition_id = "/providers/Microsoft.Authorization/policyDefinitions/cd3aa116-8754-49c9-a813-ad46512ece54"
        identity             = { type = "SystemAssigned" }
        remediations         = { all = { policy_definition_reference_id = "inherit-tag" } }
      }
    }
  }

  expect_failures = [azurerm_subscription_policy_remediation.this["initiative|all"], azurerm_subscription_policy_remediation.this["definition|all"]]
}

# An explicit name Azure would refuse fails the plan.
run "rejects_a_remediation_name_azure_refuses" {
  command = plan

  variables {
    location = "uksouth"
    policy_assignments = {
      tags = {
        policy_definition_id = "/providers/Microsoft.Authorization/policyDefinitions/cd3aa116-8754-49c9-a813-ad46512ece54"
        identity             = { type = "SystemAssigned" }
        remediations         = { first = { name = "back fill/tags" } }
      }
    }
  }

  expect_failures = [azurerm_subscription_policy_remediation.this]
}

# A remediation attribute the module does not read fails the plan, naming it.
run "rejects_an_unknown_remediation_attribute" {
  command = plan

  variables {
    location = "uksouth"
    policy_assignments = {
      tags = {
        policy_definition_id = "/providers/Microsoft.Authorization/policyDefinitions/cd3aa116-8754-49c9-a813-ad46512ece54"
        identity             = { type = "SystemAssigned" }
        remediations         = { typo = { resource_discovery = "ReEvaluateCompliance" } }
      }
    }
  }

  expect_failures = [var.policy_assignments]
}

# A value Azure does not take fails the plan: a failure percentage past 1, a part of a deployment.
run "rejects_remediation_values_azure_refuses" {
  command = plan

  variables {
    location = "uksouth"
    policy_assignments = {
      tags = {
        policy_definition_id = "/providers/Microsoft.Authorization/policyDefinitions/cd3aa116-8754-49c9-a813-ad46512ece54"
        identity             = { type = "SystemAssigned" }
        remediations         = { too_far = { failure_percentage = 2 }, half = { parallel_deployments = 1.5 }, mode = { resource_discovery_mode = "All" } }
      }
    }
  }

  expect_failures = [var.policy_assignments]
}
