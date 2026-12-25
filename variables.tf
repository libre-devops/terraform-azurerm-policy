variable "baseline_display_name_prefix" {
  description = "Branding prepended to every module-authored assignment display name (the baseline and all guardrail packs) so they are recognisable in the portal. Set null for no branding."
  type        = string
  default     = "[LibreDevOps]"
  nullable    = true
}

variable "baseline_non_compliance_message" {
  description = "Non-compliance message for every module-authored assignment (the baseline and all guardrail packs). The literal token {policy} is replaced with the policy display name; when platform_contact_email is set, a contact sentence is appended automatically."
  type        = string
  default     = "You have tried to do an action that is blocked. You cannot do this: {policy}."
}

variable "baseline_policies" {
  description = <<DESC
The curated baseline: which catalog policies to assign, keyed by catalog key (see catalog.tf; the
baseline_catalog_keys output lists every key). An empty object {} accepts the entry's curated
defaults. Optional attributes per entry:

- effect (string): override the curated default effect (validated against the definition's allowed
  effects; entries with a fixed effect accept no override).
- parameters (object of plain values): definition parameters, merged over the catalog defaults.
  Entries with required parameters (allowed_locations, allowed_vm_skus, the tag policies, ...) must
  set them here.
- enforce (bool): override enforcement mode (the require-tag pair default to false, an audit-style
  rollout for their fixed Deny effect).
- scope_id / scope_type (string): assign at a different scope than the module default; set scope_type
  when that scope id is a computed value.
- non_compliance_message (string): override the templated default message.
- not_scopes (list(string)): child scopes excluded from the assignment.
- display_name / description (string): override the derived text.
DESC

  type    = any
  default = {}

  validation {
    condition     = can({ for k, v in var.baseline_policies : k => v })
    error_message = "baseline_policies must be a map of objects keyed by catalog key."
  }

  validation {
    condition     = length(flatten([for k, v in var.baseline_policies : [for a in sort(setsubtract(keys(v), local.known_attributes.baseline_policies)) : "${k}.${a}"]])) == 0
    error_message = "baseline_policies sets attributes the module does not read, which would otherwise be ignored without a word (a typo, usually): ${join(", ", flatten([for k, v in var.baseline_policies : [for a in sort(setsubtract(keys(v), local.known_attributes.baseline_policies)) : "${k}.${a}"]]))}. Known attributes: ${join(", ", local.known_attribute_help.baseline_policies)}."
  }
}

variable "definition_management_group_id" {
  description = <<DESC
Management group id (/providers/Microsoft.Management/managementGroups/<name>) where the
module-authored definitions and initiatives are created: everything from policy_library_path, and the
NSP, resource group lock, RBAC and NSG guardrail packs. Null (the default) creates them in the
provider's subscription. Set it when those are assigned at a management group, because a definition
must live at or above every scope it is assigned to. policy_definitions and policy_set_definitions
entries keep their own management_group_id.
DESC

  type    = string
  default = null

  validation {
    condition     = var.definition_management_group_id == null || can(regex("^/providers/[Mm]icrosoft\\.[Mm]anagement/managementGroups/[^/]+$", coalesce(var.definition_management_group_id, "-")))
    error_message = "definition_management_group_id must be a management group id: /providers/Microsoft.Management/managementGroups/<name>."
  }
}

variable "location" {
  description = "Azure region stamped on identity-bearing assignments (Modify / DeployIfNotExists policies require a located managed identity). Required when any baseline or engine assignment carries an identity."
  type        = string
  default     = null
}

variable "platform_contact_email" {
  description = "Contact address appended to every module-authored non-compliance message (\"Please contact <email> for more info.\"). Null (the default) appends nothing."
  type        = string
  default     = null
}

variable "policy_assignments" {
  description = <<DESC
Policy assignments, keyed by assignment name. The target is exactly one of policy_definition_id (a
full definition or initiative id, built-in or external), definition_key, or set_definition_key (keys
of this module call's custom definitions/sets, resolved for you). The scope type (management group,
subscription, resource group, or resource) is detected from the effective scope_id and routed to the
matching azurerm resource; set scope_type explicitly when the scope id is a computed value. Optional
attributes per entry:

- scope_id / scope_type (string): defaults to the module scope.
- parameters: plain values wrapped into the ARM assignment format for you, or a pre-rendered JSON
  string passed through as-is.
- display_name, description, metadata, enforce (bool, default true), not_scopes (list), location,
  name (overrides the map key).
- non_compliance_messages (list of { content, policy_definition_reference_id }).
- identity ({ type = SystemAssigned | UserAssigned, identity_ids }) with location for Modify /
  DeployIfNotExists policies; identity_role_definition_ids (list of role definition GUIDs, from the
  policy definition's roleDefinitionIds) grants the identity those roles at the assignment scope.
- overrides (list of { value, selectors = [{ kind, in, not_in }] }, kind being
  policyDefinitionReferenceId to override chosen members of an initiative) and resource_selectors
  (list of { name, selectors = [{ kind, in, not_in }] }).
- remediations (map of remediation tasks, keyed by a short name): each brings the resources that
  already break a DeployIfNotExists or Modify policy into line, once, when it is created. Each takes
  policy_definition_reference_id (the initiative member to remediate, which Azure requires for an
  initiative), location_filters (list), failure_percentage (0 to 1), parallel_deployments and
  resource_count (whole numbers from 1), resource_discovery_mode (ExistingNonCompliant or
  ReEvaluateCompliance; not at management group scope, where Azure does not take it) and name
  (letters, digits, '.', '_' and '-', at most 64; defaults to "<assignment name>-<key>").
DESC

  type    = any
  default = {}

  validation {
    condition     = can({ for k, v in var.policy_assignments : k => v })
    error_message = "policy_assignments must be a map of objects keyed by assignment name."
  }

  validation {
    condition = length(concat(
      flatten([for k, v in var.policy_assignments : [for a in sort(setsubtract(keys(v), local.known_attributes.policy_assignments)) : "${k}.${a}"]]),
      flatten([for k, v in var.policy_assignments : [for name, identity in v : [for a in sort(setsubtract(keys(identity), local.known_attributes.identity)) : "${k}.identity.${a}"] if name == "identity" && identity != null]]),
      flatten([for k, v in var.policy_assignments : [for name, items in v : [for i, item in items : [for a in sort(setsubtract(keys(item), local.known_attributes.non_compliance_messages)) : "${k}.non_compliance_messages[${i}].${a}"]] if name == "non_compliance_messages" && items != null]]),
      flatten([for k, v in var.policy_assignments : [for name, items in v : [for i, item in items : [for a in sort(setsubtract(keys(item), local.known_attributes.overrides)) : "${k}.overrides[${i}].${a}"]] if name == "overrides" && items != null]]),
      flatten([for k, v in var.policy_assignments : [for name, items in v : [for i, item in items : [for a in sort(setsubtract(keys(item), local.known_attributes.resource_selectors)) : "${k}.resource_selectors[${i}].${a}"]] if name == "resource_selectors" && items != null]]),
      flatten([for k, v in var.policy_assignments : [for name, items in v : [for rk, item in items : [for a in sort(setsubtract(keys(item), local.known_attributes.remediations)) : "${k}.remediations.${rk}.${a}"]] if name == "remediations" && items != null]]),
    )) == 0
    error_message = "policy_assignments sets attributes the module does not read, which would otherwise be ignored without a word (a typo, usually): ${join(", ", concat(
      flatten([for k, v in var.policy_assignments : [for a in sort(setsubtract(keys(v), local.known_attributes.policy_assignments)) : "${k}.${a}"]]),
      flatten([for k, v in var.policy_assignments : [for name, identity in v : [for a in sort(setsubtract(keys(identity), local.known_attributes.identity)) : "${k}.identity.${a}"] if name == "identity" && identity != null]]),
      flatten([for k, v in var.policy_assignments : [for name, items in v : [for i, item in items : [for a in sort(setsubtract(keys(item), local.known_attributes.non_compliance_messages)) : "${k}.non_compliance_messages[${i}].${a}"]] if name == "non_compliance_messages" && items != null]]),
      flatten([for k, v in var.policy_assignments : [for name, items in v : [for i, item in items : [for a in sort(setsubtract(keys(item), local.known_attributes.overrides)) : "${k}.overrides[${i}].${a}"]] if name == "overrides" && items != null]]),
      flatten([for k, v in var.policy_assignments : [for name, items in v : [for i, item in items : [for a in sort(setsubtract(keys(item), local.known_attributes.resource_selectors)) : "${k}.resource_selectors[${i}].${a}"]] if name == "resource_selectors" && items != null]]),
      flatten([for k, v in var.policy_assignments : [for name, items in v : [for rk, item in items : [for a in sort(setsubtract(keys(item), local.known_attributes.remediations)) : "${k}.remediations.${rk}.${a}"]] if name == "remediations" && items != null]]),
    ))}. Known attributes: ${join(", ", local.known_attribute_help.policy_assignments)}."
  }

  # The values a remediation task takes. Whether resource_discovery_mode suits the scope is checked
  # on the management group resource, since the scope is only known there.
  validation {
    condition = alltrue(flatten([
      for k, v in var.policy_assignments : [
        for name, items in v : [
          for rk, r in items : [
            contains(["ExistingNonCompliant", "ReEvaluateCompliance"], coalesce(lookup(r, "resource_discovery_mode", null), "ExistingNonCompliant")),
            lookup(r, "failure_percentage", null) == null ? true : (lookup(r, "failure_percentage", 0) >= 0 && lookup(r, "failure_percentage", 0) <= 1),
            lookup(r, "parallel_deployments", null) == null ? true : (lookup(r, "parallel_deployments", 1) >= 1 && floor(lookup(r, "parallel_deployments", 1)) == lookup(r, "parallel_deployments", 1)),
            lookup(r, "resource_count", null) == null ? true : (lookup(r, "resource_count", 1) >= 1 && floor(lookup(r, "resource_count", 1)) == lookup(r, "resource_count", 1)),
          ]
        ] if name == "remediations" && items != null
      ]
    ]))
    error_message = "A remediation in policy_assignments has a value Azure does not take: resource_discovery_mode is ExistingNonCompliant or ReEvaluateCompliance, failure_percentage is from 0 to 1, and parallel_deployments and resource_count are whole numbers from 1."
  }
}

variable "policy_definitions" {
  description = <<DESC
Custom policy definitions, keyed by definition name. Attributes per entry:

- display_name (string, required).
- policy_rule (required): the rule as an HCL object (encoded for you) or a pre-rendered JSON string,
  so a rule can live inline or in a versioned .json file loaded with file().
- mode (string): All (default), Indexed, or a resource-provider data-plane mode.
- parameters / metadata: HCL object or JSON string.
- description (string), name (string, overrides the map key), management_group_id (string, defines at
  a management group instead of the subscription).
DESC

  type    = any
  default = {}

  validation {
    condition     = can({ for k, v in var.policy_definitions : k => v })
    error_message = "policy_definitions must be a map of objects keyed by definition name."
  }

  validation {
    condition     = length(flatten([for k, v in var.policy_definitions : [for a in sort(setsubtract(keys(v), local.known_attributes.policy_definitions)) : "${k}.${a}"]])) == 0
    error_message = "policy_definitions sets attributes the module does not read, which would otherwise be ignored without a word (a typo, usually): ${join(", ", flatten([for k, v in var.policy_definitions : [for a in sort(setsubtract(keys(v), local.known_attributes.policy_definitions)) : "${k}.${a}"]]))}. Known attributes: ${join(", ", local.known_attribute_help.policy_definitions)}."
  }
}

variable "policy_exemptions" {
  description = <<DESC
Policy exemptions, keyed by exemption name. The exempted assignment is exactly one of
policy_assignment_id (a full id), assignment_key (a key of policy_assignments), or baseline_key (a key
of baseline_policies). scope_id defaults to the module scope; the scope type is detected and routed to
the matching azurerm resource (set scope_type when the scope id is computed). Optional attributes per
entry:

- exemption_category (Waiver or Mitigated, default Waiver), expires_on (RFC3339; Waivers warn without
  one), display_name, description, metadata, name (overrides the map key).
- policy_definition_reference_ids (list): exempt only specific members of an initiative.
DESC

  type    = any
  default = {}

  validation {
    condition     = can({ for k, v in var.policy_exemptions : k => v })
    error_message = "policy_exemptions must be a map of objects keyed by exemption name."
  }

  validation {
    condition     = length(flatten([for k, v in var.policy_exemptions : [for a in sort(setsubtract(keys(v), local.known_attributes.policy_exemptions)) : "${k}.${a}"]])) == 0
    error_message = "policy_exemptions sets attributes the module does not read, which would otherwise be ignored without a word (a typo, usually): ${join(", ", flatten([for k, v in var.policy_exemptions : [for a in sort(setsubtract(keys(v), local.known_attributes.policy_exemptions)) : "${k}.${a}"]]))}. Known attributes: ${join(", ", local.known_attribute_help.policy_exemptions)}."
  }
}

variable "policy_library_include" {
  description = <<DESC
Names of the definitions and initiatives to create from policy_library_path. The library's own
definitions that a named initiative is made of come with it. Null (the default) creates everything in
the folder. A name the folder does not have fails the plan.
DESC

  type    = set(string)
  default = null
}

variable "policy_library_name_suffix" {
  description = "Appended to the Azure name of everything loaded from policy_library_path (the key, which assignments use, stays the file's name). Custom definitions are unique per subscription or management group, so set it when several module calls load the same library into one."
  type        = string
  default     = ""
  nullable    = false
}

variable "policy_library_path" {
  description = <<DESC
A folder of policy definition and initiative files, each in the JSON Azure itself uses: what the
portal exports, what az policy definition show prints, and the Azure Landing Zones library's shape
({ "name": ..., "properties": { ... } }). Every .json file below the folder, subfolders included, is
created with no map entry: a file whose properties hold a policyRule is a definition, one whose
properties hold policyDefinitions is an initiative, and anything else fails the plan naming the file.

The key is the file's name property, or the file name less .json when it has none, and assignments
reference it with definition_key or set_definition_key like any other. An initiative member whose
policyDefinitionId ends in the name of a custom definition this module call creates (from the
library, policy_definitions or a guardrail pack) is pointed at that definition whatever scope the id
names, so a file exported from another management group or tenant loads unchanged. Built-in ids and
anything else pass through as written. The library is created at definition_management_group_id.
Typically "$${path.root}/policies".
DESC

  type    = string
  default = null
}

variable "policy_set_definitions" {
  description = <<DESC
Custom initiatives (policy set definitions), keyed by set name. Attributes per entry:

- display_name (string, required).
- policy_definition_references (list, required): each reference sets exactly one of
  policy_definition_id (full id, built-in or external) or definition_key (a key of policy_definitions
  in this module call, resolved for you), plus optional parameter_values (HCL object or JSON string),
  reference_id, policy_group_names, and version (the member definition's version, such as 1.*.*, for a
  built-in that has versions).
- policy_definition_groups (list): name (required), display_name, category, description,
  additional_metadata_resource_id.
- parameters / metadata: HCL object or JSON string.
- description (string), name (string, overrides the map key), management_group_id (string).
DESC

  type    = any
  default = {}

  validation {
    condition     = can({ for k, v in var.policy_set_definitions : k => v })
    error_message = "policy_set_definitions must be a map of objects keyed by set name."
  }

  validation {
    condition = length(concat(
      flatten([for k, v in var.policy_set_definitions : [for a in sort(setsubtract(keys(v), local.known_attributes.policy_set_definitions)) : "${k}.${a}"]]),
      flatten([for k, v in var.policy_set_definitions : [for name, items in v : [for i, item in items : [for a in sort(setsubtract(keys(item), local.known_attributes.policy_definition_references)) : "${k}.policy_definition_references[${i}].${a}"]] if name == "policy_definition_references" && items != null]]),
      flatten([for k, v in var.policy_set_definitions : [for name, items in v : [for i, item in items : [for a in sort(setsubtract(keys(item), local.known_attributes.policy_definition_groups)) : "${k}.policy_definition_groups[${i}].${a}"]] if name == "policy_definition_groups" && items != null]]),
    )) == 0
    error_message = "policy_set_definitions sets attributes the module does not read, which would otherwise be ignored without a word (a typo, usually): ${join(", ", concat(
      flatten([for k, v in var.policy_set_definitions : [for a in sort(setsubtract(keys(v), local.known_attributes.policy_set_definitions)) : "${k}.${a}"]]),
      flatten([for k, v in var.policy_set_definitions : [for name, items in v : [for i, item in items : [for a in sort(setsubtract(keys(item), local.known_attributes.policy_definition_references)) : "${k}.policy_definition_references[${i}].${a}"]] if name == "policy_definition_references" && items != null]]),
      flatten([for k, v in var.policy_set_definitions : [for name, items in v : [for i, item in items : [for a in sort(setsubtract(keys(item), local.known_attributes.policy_definition_groups)) : "${k}.policy_definition_groups[${i}].${a}"]] if name == "policy_definition_groups" && items != null]]),
    ))}. Known attributes: ${join(", ", local.known_attribute_help.policy_set_definitions)}."
  }
}

variable "scope_id" {
  description = <<DESC
The default scope assignments and exemptions attach to when an entry does not set its own scope_id: a
management group id (/providers/Microsoft.Management/managementGroups/<name>), a subscription id
(/subscriptions/<guid>), a resource group id, or a single resource id. Required when baseline_policies
is used; optional when every engine entry carries its own scope.
DESC

  type    = string
  default = null
}

variable "scope_type" {
  description = <<DESC
Explicit scope type for scope_id: management_group, subscription, resource_group, or resource. Usually
unnecessary (the type is detected from the scope string), but REQUIRED when scope_id is a computed
value (for example a resource group id from a resource created in the same plan), because Terraform
cannot inspect an unknown string to route the assignment. Entries can override with their own
scope_type alongside their own scope_id.
DESC

  type    = string
  default = null

  validation {
    condition     = var.scope_type == null || contains(["management_group", "subscription", "resource_group", "resource"], coalesce(var.scope_type, "subscription"))
    error_message = "scope_type must be management_group, subscription, resource_group, or resource."
  }
}

variable "timeouts" {
  description = "Timeouts for every resource's create, read, update and delete, as Go durations such as 30m. Unset keys use the provider's defaults (role assignments take no update timeout)."
  type = object({
    create = optional(string)
    delete = optional(string)
    read   = optional(string)
    update = optional(string)
  })
  default = {}
}
