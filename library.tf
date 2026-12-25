# The policy library: definition and initiative files loaded from var.policy_library_path, in the JSON
# Azure itself uses ({ "name": ..., "properties": { ... } }), so a file exported from the portal, printed
# by az policy definition show, or taken from the Azure Landing Zones library loads as it is. Each file
# becomes an entry of the same normalised maps the policy_definitions and policy_set_definitions
# inputs feed, so assignments and exemptions treat library items like any other.

locals {
  library_files = var.policy_library_path == null ? [] : sort(tolist(fileset(var.policy_library_path, "**/*.json")))

  # try() and not a bare jsondecode: a file that is not JSON then fails the guard below by name, where
  # jsondecode alone reports only the call in this module.
  library_documents = {
    for f in local.library_files : f => try(jsondecode(file("${var.policy_library_path}/${f}")), null)
  }

  library_kind = {
    for f, doc in local.library_documents : f => (
      doc == null ? "unreadable" :
      can(doc.properties.policyRule) ? "definition" :
      can(doc.properties.policyDefinitions) ? "initiative" :
      "unrecognised"
    )
  }

  library_names = {
    for f, doc in local.library_documents : f => try(coalesce(tostring(doc.name)), trimsuffix(basename(f), ".json"))
  }

  # Grouped (the trailing ...) so two files with one name reach the guard instead of a duplicate key
  # error; the first file in path order is used.
  library_all_definitions = { for f, kind in local.library_kind : local.library_names[f] => f... if kind == "definition" }
  library_all_initiatives = { for f, kind in local.library_kind : local.library_names[f] => f... if kind == "initiative" }

  # With policy_library_include, only the names it gives, and the library definitions the initiatives
  # among them are made of.
  library_included = var.policy_library_include == null ? toset(concat(keys(local.library_all_definitions), keys(local.library_all_initiatives))) : setunion(
    var.policy_library_include,
    flatten([
      for name in var.policy_library_include : [
        for member in try(local.library_documents[local.library_all_initiatives[name][0]].properties.policyDefinitions, []) :
        try(regex("[^/]+$", member.policyDefinitionId), "")
        if !startswith(lower(try(member.policyDefinitionId, "/providers/microsoft.authorization/")), "/providers/microsoft.authorization/")
      ]
    ]),
  )
  library_definition_files = { for name, files in local.library_all_definitions : name => files if contains(local.library_included, name) }
  library_initiative_files = { for name, files in local.library_all_initiatives : name => files if contains(local.library_included, name) }

  # Azure writes createdBy, createdOn, updatedBy and updatedOn into metadata itself. An exported file
  # carries them, and sending them back would fight the platform on every plan.
  library_metadata = {
    for f, doc in local.library_documents : f => (
      try(doc.properties.metadata, null) == null ? null : jsonencode({
        for k, v in doc.properties.metadata : k => v if !contains(["createdBy", "createdOn", "updatedBy", "updatedOn"], k)
      })
    ) if contains(["definition", "initiative"], local.library_kind[f])
  }

  library_definitions_cfg = {
    for name, files in local.library_definition_files : name => {
      name                = "${name}${var.policy_library_name_suffix}"
      display_name        = try(local.library_documents[files[0]].properties.displayName, name)
      description         = try(local.library_documents[files[0]].properties.description, null)
      mode                = try(coalesce(local.library_documents[files[0]].properties.mode), "All")
      policy_rule         = jsonencode(local.library_documents[files[0]].properties.policyRule)
      parameters          = try(local.library_documents[files[0]].properties.parameters, null) == null ? null : jsonencode(local.library_documents[files[0]].properties.parameters)
      metadata            = local.library_metadata[files[0]]
      management_group_id = var.definition_management_group_id
    }
  }

  # Every custom definition this module call creates, by key and by its Azure name, so an initiative
  # member can point at one whatever scope its id was exported from.
  definition_key_by_name = merge(
    { for name, keys in { for k, d in local.definitions_cfg : d.name => k... if d.name != null } : name => keys[0] },
    { for k, d in local.definitions_cfg : k => k },
  )

  # The definition key each library initiative member resolves to, or null to keep its id as written.
  # Built-in ids are never resolved, so a custom definition named like a built-in GUID cannot capture
  # one.
  library_member_keys = {
    for name, files in local.library_initiative_files : name => [
      for member in local.library_documents[files[0]].properties.policyDefinitions : try(
        startswith(lower(member.policyDefinitionId), "/providers/microsoft.authorization/policydefinitions/")
        ? null
        : lookup(local.definition_key_by_name, regex("[^/]+$", member.policyDefinitionId), null),
        null
      )
    ]
  }

  library_initiatives_cfg = {
    for name, files in local.library_initiative_files : name => {
      name                = "${name}${var.policy_library_name_suffix}"
      display_name        = try(local.library_documents[files[0]].properties.displayName, name)
      description         = try(local.library_documents[files[0]].properties.description, null)
      parameters          = try(local.library_documents[files[0]].properties.parameters, null) == null ? null : jsonencode(local.library_documents[files[0]].properties.parameters)
      metadata            = local.library_metadata[files[0]]
      management_group_id = var.definition_management_group_id

      policy_definition_references = [
        for i, member in local.library_documents[files[0]].properties.policyDefinitions : {
          policy_definition_id = local.library_member_keys[name][i] == null ? try(member.policyDefinitionId, null) : null
          definition_key       = local.library_member_keys[name][i]
          parameter_values     = try(member.parameters, null) == null ? null : jsonencode(member.parameters)
          reference_id         = try(member.policyDefinitionReferenceId, null)
          policy_group_names   = try(member.groupNames, null)
          version              = try(member.definitionVersion, null)
        }
      ]

      policy_definition_groups = [
        for g in try(coalesce(local.library_documents[files[0]].properties.policyDefinitionGroups), []) : {
          name                            = g.name
          display_name                    = try(g.displayName, null)
          category                        = try(g.category, null)
          description                     = try(g.description, null)
          additional_metadata_resource_id = try(g.additionalMetadataId, null)
        }
      ]
    }
  }

  # What the guard reports, one list per problem.
  library_problems = {
    unknown      = var.policy_library_include == null ? [] : sort(setsubtract(var.policy_library_include, concat(keys(local.library_all_definitions), keys(local.library_all_initiatives))))
    unreadable   = sort([for f, kind in local.library_kind : f if kind == "unreadable"])
    unrecognised = sort([for f, kind in local.library_kind : f if kind == "unrecognised"])
    duplicates = sort(concat(
      [for name, files in local.library_definition_files : "${name} (${join(", ", files)})" if length(files) > 1],
      [for name, files in local.library_initiative_files : "${name} (${join(", ", files)})" if length(files) > 1],
    ))
    collisions = sort(concat(
      tolist(setintersection(toset(keys(local.library_definition_files)), toset(concat(keys(var.policy_definitions), keys(local.nsp_definitions_cfg), keys(local.rg_locks_definitions_cfg), keys(local.governance_definitions_cfg))))),
      tolist(setintersection(toset(keys(local.library_initiative_files)), toset(keys(var.policy_set_definitions)))),
    ))
    unnamed = sort([
      for f, kind in local.library_kind : f
      if contains(["definition", "initiative"], kind) && try(length(trimspace(local.library_documents[f].properties.displayName)) == 0, true)
    ])
    empty = sort(concat(
      [for f, kind in local.library_kind : f if kind == "definition" && try(local.library_documents[f].properties.policyRule == null, true)],
      [for f, kind in local.library_kind : f if kind == "initiative" && try(length(local.library_documents[f].properties.policyDefinitions) == 0, true)],
    ))
    unaddressed = sort(flatten([
      for name, files in local.library_initiative_files : [
        for i, member in local.library_documents[files[0]].properties.policyDefinitions : "${files[0]} member ${i}"
        if try(length(trimspace(member.policyDefinitionId)) == 0, true)
      ]
    ]))
  }
}

# Fails the plan on a library that would otherwise load wrongly or not at all, naming each file.
resource "terraform_data" "library_guard" {
  count = var.policy_library_path == null ? 0 : 1

  input = local.library_files

  lifecycle {
    precondition {
      condition     = length(local.library_files) > 0
      error_message = "policy_library_path \"${coalesce(var.policy_library_path, "-")}\" holds no .json files. Check the path: it is read relative to where Terraform runs unless built from path.root or path.module."
    }
    precondition {
      condition     = length(local.library_problems.unknown) == 0
      error_message = "policy_library_include names what the library does not have: ${join(", ", local.library_problems.unknown)}."
    }
    precondition {
      condition     = length(local.library_problems.unreadable) == 0
      error_message = "These policy library files are not valid JSON: ${join(", ", local.library_problems.unreadable)}."
    }
    precondition {
      condition     = length(local.library_problems.unrecognised) == 0
      error_message = "These policy library files are neither a definition (properties.policyRule) nor an initiative (properties.policyDefinitions): ${join(", ", local.library_problems.unrecognised)}. Keep test cases and other JSON outside the library folder."
    }
    precondition {
      condition     = length(local.library_problems.duplicates) == 0
      error_message = "Several policy library files share a name, and only the first would be created: ${join("; ", local.library_problems.duplicates)}."
    }
    precondition {
      condition     = length(local.library_problems.collisions) == 0
      error_message = "These policy library names are also keys of policy_definitions, policy_set_definitions or a guardrail pack, so one would replace the other: ${join(", ", local.library_problems.collisions)}. Rename one."
    }
    precondition {
      condition     = length(local.library_problems.unnamed) == 0
      error_message = "These policy library files have no properties.displayName, which Azure requires: ${join(", ", local.library_problems.unnamed)}."
    }
    precondition {
      condition     = length(local.library_problems.empty) == 0
      error_message = "These policy library files have an empty policyRule or no policyDefinitions: ${join(", ", local.library_problems.empty)}."
    }
    precondition {
      condition     = length(local.library_problems.unaddressed) == 0
      error_message = "These policy library initiative members have no policyDefinitionId: ${join(", ", local.library_problems.unaddressed)}."
    }
  }
}
