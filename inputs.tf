# The attributes each map and guardrail input accepts. The inputs are typed `any`, because entries
# carry parameters of different shapes and Terraform must give every element of a map(object) one
# type, so Terraform itself would accept an attribute the module never reads (a typo such as
# enforced = false, silently ignored). The validations in variables.tf and the guardrail files fail
# the plan on any attribute not listed here, naming it.
#
# The checks themselves are written out in each validation, because a local that reads a variable
# cannot feed that variable's validation (Terraform reports a cycle). They read keys() directly,
# never through try() or can(): those return a wholly unknown value when an entry holds a computed
# value (a scope id from a resource in the same plan), which would skip the check for exactly the
# entries most likely to be new. A nested list or object is reached by looping over the entry's own
# attributes and keeping the one by that name: a ternary would have to return tuples of different
# lengths, which Terraform refuses.

locals {
  known_attributes = {
    baseline_policies = [
      "description", "display_name", "effect", "enforce", "non_compliance_message", "not_scopes",
      "parameters", "scope_id", "scope_type",
    ]
    policy_definitions = [
      "description", "display_name", "management_group_id", "metadata", "mode", "name", "parameters",
      "policy_rule",
    ]
    policy_set_definitions = [
      "description", "display_name", "management_group_id", "metadata", "name", "parameters",
      "policy_definition_groups", "policy_definition_references",
    ]
    policy_definition_references = [
      "definition_key", "parameter_values", "policy_definition_id", "policy_group_names", "reference_id",
      "version",
    ]
    policy_definition_groups = [
      "additional_metadata_resource_id", "category", "description", "display_name", "name",
    ]
    policy_assignments = [
      "definition_key", "description", "display_name", "enforce", "identity",
      "identity_role_definition_ids", "location", "metadata", "name", "non_compliance_messages",
      "not_scopes", "overrides", "parameters", "policy_definition_id", "remediations",
      "resource_selectors", "scope_id", "scope_type", "set_definition_key",
    ]
    identity                = ["identity_ids", "type"]
    non_compliance_messages = ["content", "policy_definition_reference_id"]
    overrides               = ["selectors", "value"]
    remediations = [
      "failure_percentage", "location_filters", "name", "parallel_deployments",
      "policy_definition_reference_id", "resource_count", "resource_discovery_mode",
    ]
    resource_selectors = ["name", "selectors"]
    policy_exemptions = [
      "assignment_key", "baseline_key", "description", "display_name", "exemption_category",
      "expires_on", "metadata", "name", "policy_assignment_id", "policy_definition_reference_ids",
      "scope_id", "scope_type",
    ]
    nsp_guardrails = [
      "access_mode_effect", "approved_perimeter_ids", "definition_name_suffix", "require_association_for",
    ]
    rg_lock_guardrails = [
      "cannotdelete_tag_values", "definition_name_suffix", "effect", "lock_notes", "readonly_tag_values",
      "tag_name",
    ]
    rbac_guardrails = ["approved_role_definition_ids", "definition_name_suffix", "effect", "principal_types"]
    nsg_guardrails  = ["definition_name_suffix", "effect"]
  }

  # What each validation message lists as known, nested attributes included.
  known_attribute_help = {
    baseline_policies  = local.known_attributes.baseline_policies
    policy_definitions = local.known_attributes.policy_definitions
    policy_set_definitions = concat(
      local.known_attributes.policy_set_definitions,
      [for a in local.known_attributes.policy_definition_references : "policy_definition_references[].${a}"],
      [for a in local.known_attributes.policy_definition_groups : "policy_definition_groups[].${a}"],
    )
    policy_assignments = concat(
      local.known_attributes.policy_assignments,
      [for a in local.known_attributes.identity : "identity.${a}"],
      [for a in local.known_attributes.non_compliance_messages : "non_compliance_messages[].${a}"],
      [for a in local.known_attributes.overrides : "overrides[].${a}"],
      [for a in local.known_attributes.remediations : "remediations.KEY.${a}"],
      [for a in local.known_attributes.resource_selectors : "resource_selectors[].${a}"],
    )
    policy_exemptions  = local.known_attributes.policy_exemptions
    nsp_guardrails     = local.known_attributes.nsp_guardrails
    rg_lock_guardrails = local.known_attributes.rg_lock_guardrails
    rbac_guardrails    = local.known_attributes.rbac_guardrails
    nsg_guardrails     = local.known_attributes.nsg_guardrails
  }

}
