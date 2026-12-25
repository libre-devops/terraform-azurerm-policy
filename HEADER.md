<!--
  Keep the title and badges OUTSIDE the centered <div>: the Terraform Registry's markdown renderer
  does not parse markdown inside an HTML block, so a # heading or [![badge]] in the div renders as
  literal text on the registry. Only the logo (HTML) goes in the div.
-->
<div align="center">
  <a href="https://libredevops.org">
    <picture>
      <source media="(prefers-color-scheme: dark)" srcset="https://libredevops.org/assets/libre-devops-white.png">
      <img alt="Libre DevOps" src="https://libredevops.org/assets/libre-devops-black.png" width="300">
    </picture>
  </a>
</div>

# Terraform Azure Policy

A KISS Azure Policy module: a curated baseline of sensible built-in policies and compliance packs to
get you governing quickly, a policy library folder where dropping in a JSON file is all it takes to
create a definition or initiative, and a simple engine for your own definitions, initiatives,
assignments, and exemptions at any scope.

[![CI](https://github.com/libre-devops/terraform-azurerm-policy/actions/workflows/ci.yml/badge.svg)](https://github.com/libre-devops/terraform-azurerm-policy/actions/workflows/ci.yml)
[![Release](https://img.shields.io/github/v/release/libre-devops/terraform-azurerm-policy?sort=semver&label=release)](https://github.com/libre-devops/terraform-azurerm-policy/releases/latest)
[![Terraform Registry](https://img.shields.io/badge/registry-libre--devops-7B42BC?logo=terraform&logoColor=white)](https://registry.terraform.io/namespaces/libre-devops)
[![License](https://img.shields.io/github/license/libre-devops/terraform-azurerm-policy)](./LICENSE)

---

## Overview

This is deliberately NOT an enterprise landing-zone framework clone. It is the pragmatic middle
ground: far better scale and consistency than clicking policies together manually, without the
ceremony of a full ALZ policy estate. The layers, all in one module:

- **The curated baseline** (`baseline_policies`): a catalog of sensible BUILT-IN Microsoft policies,
  assigned individually so each is toggled, tuned, and exempted on its own. Adding a policy is one map
  entry; Microsoft maintains the definitions. Hard technical guardrails default to **Deny** (storage
  public access, secure transfer, TLS floors, key vault soft delete, vault firewall, NIC public IPs,
  App Service HTTPS, SQL TLS); behavioural or noisy policies default to **Audit**; the fixed-Deny
  require-tag pair roll out in **DoNotEnforce** until you escalate them. Every entry's GUID, parameter
  names, allowed effects, and role requirements were verified against the live platform, and every
  default is overridable per entry. The `baseline_catalog_keys` output lists the catalog.
- **Deploying initiatives**, in the same catalog: `diagnostics_to_workspace` (allLogs resource logs
  to a Log Analytics workspace, about 140 resource types) and `defender_plans` (every Defender for
  Cloud plan, billed per resource), each with its managed identity and role grants handled.
- **Compliance packs**, in the same catalog: Microsoft cloud security benchmark (v1 and v2), CIS Azure
  Foundations v3.0.0, NIST SP 800-53 R5.1.1, PCI DSS v4, the NCSC Cyber Assessment Framework v3.2,
  Cyber Essentials v3.1, UK OFFICIAL and UK NHS, and ISO 27001:2013, each one map entry
  (`cis_azure_3_0_0 = {}`). They report and change nothing, apart from UK OFFICIAL and ISO 27001, whose
  Guest Configuration members add an identity and an extension to virtual machines: those two start in
  DoNotEnforce, with their identity and its Contributor grant in place for when you enforce them.
- **The policy library** (`policy_library_path`): a folder of definition and initiative files in the
  JSON Azure itself uses. Every file in it is created, with no map entry; see
  [The policy library](#the-policy-library).
- **The engine** (`policy_definitions`, `policy_set_definitions`, `policy_assignments`,
  `policy_exemptions`): your own policies, cleanly. A custom policy is one versioned .json rule file
  (hand-written or exported from the portal) plus one map entry, or an inline HCL object; assignments
  and initiatives reference it by key and the module resolves the ids. Assignments target anything
  (custom or built-in) at **any scope** (management group, subscription, resource group, or single
  resource, detected from the scope id and routed to the right resource), and exemptions target an
  assignment by key.
- **NSP guardrails** (`nsp_guardrails`): ready-made custom policies for network security perimeters,
  where no built-ins exist. One opt-in flags NSP associations not in Enforced access mode, and (given
  `approved_perimeter_ids`) audits storage accounts and key vaults that are not associated with one of
  YOUR approved perimeters. The rules ship as versioned JSON under [`policies/`](./policies) and run
  through the module's own engine.

Enterprise conveniences handled for you: plain parameter values are wrapped into the ARM assignment
format; Modify / DeployIfNotExists assignments get a system-assigned identity and the module grants it
the roles the definition requires at the assignment scope; remediation tasks bring the resources
already there into line (see [Remediation tasks](#remediation-tasks)); non-compliance messages are templated;
management-group assignment names longer than Azure's 24-character cap fall back to a stable hash; and
misconfiguration (unknown catalog key, missing required parameters, invalid effect, missing scope)
fails the plan with a specific message.

One rule to remember: when a scope id is **computed** (a resource group created in the same plan, for
example), set `scope_type` explicitly, because Terraform cannot inspect an unknown string to route the
assignment.

## The policy library

Point `policy_library_path` at a folder and every `.json` file below it, subfolders included, is
created. Each file is one definition or initiative in the shape the portal exports and
`az policy definition show` prints, which is also the Azure Landing Zones library's shape:

```json
{
  "name": "tag-value-allowed",
  "properties": {
    "displayName": "Tag values should come from an allowed list",
    "mode": "Indexed",
    "parameters": { "...": "..." },
    "policyRule": { "if": { "...": "..." }, "then": { "effect": "[parameters('effect')]" } }
  }
}
```

- A file whose `properties` hold a `policyRule` is a definition; one whose `properties` hold
  `policyDefinitions` is an initiative. Anything else fails the plan naming the file, as do a file that
  is not JSON, two files with one name, a missing `displayName`, and a name that is also a
  `policy_definitions` or `policy_set_definitions` key. Keep test cases out of the folder.
- The key is the file's `name` (or its file name less `.json`). Assign a library item with
  `definition_key` or `set_definition_key`, and exempt it like any other assignment; the
  `policy_library` output lists every key and the file it came from.
- An initiative member whose `policyDefinitionId` ends in the name of a definition this module call
  creates is pointed at that definition, whatever scope the id names. So a member can be written as
  `/providers/Microsoft.Management/managementGroups/placeholder/providers/Microsoft.Authorization/policyDefinitions/tag-value-allowed`,
  and an initiative exported from another management group or tenant loads unchanged. Built-in ids
  (`/providers/Microsoft.Authorization/policyDefinitions/<guid>`) are never rewritten, and a member's
  `definitionVersion` pins a built-in's version (`1.*.*`).
- `policy_library_include` takes only some of the folder: the definitions and initiatives you name, and the
  library's own definitions that those initiatives are made of. Null, the default, creates everything. A
  name the folder does not have fails the plan.
- `createdBy`, `createdOn`, `updatedBy` and `updatedOn` are dropped from metadata: Azure writes them
  itself, so sending an exported file's values back would differ on every plan.
- Library items are created at `definition_management_group_id`, or in the provider's subscription
  when that is null. A definition must live at or above every scope it is assigned to, so set it when
  you assign at a management group. `policy_library_name_suffix` is appended to each Azure name (not
  the key) when several module calls load one library into the same place.

The [libre-devops/azure-policies](https://github.com/libre-devops/azure-policies) repository is a
complete library built this way: guardrail initiatives by area, built-ins wherever one exists, custom
definitions only where none does, each with tests.

## Inputs are checked

The map inputs are typed `any`, because their entries carry parameters of different shapes and
Terraform gives every element of a `map(object)` one type. Terraform would therefore accept an
attribute the module never reads, so a typo such as `enforced = false` used to be ignored without a
word. Every map and guardrail input now fails the plan on an attribute it does not read, nested ones
included (`policy_definition_references[0].parameters`, which should be `parameter_values`), naming
each and listing the attributes it accepts.

## Remediation tasks

Azure applies a DeployIfNotExists or Modify policy by itself only to resources created or changed
after the policy is assigned. The resources already there need a remediation task. Give a
`policy_assignments` entry `remediations`, a map of tasks keyed by a short name, and each is created
at the assignment's scope. Here an initiative that deploys the Microsoft Defender for Endpoint agent
remediates two of its members:

```hcl
policy_assignments = {
  mde = {
    scope_id                     = "/subscriptions/00000000-0000-0000-0000-000000000000"
    set_definition_key           = "deploy-mde"
    parameters                   = { effect = "DeployIfNotExists" }
    identity                     = { type = "SystemAssigned" }
    identity_role_definition_ids = ["b24988ac-6180-42a0-ab88-20f7382dd24c"] # Contributor, as the members ask
    remediations = {
      windows-vms = { policy_definition_reference_id = "deploy-mde-windows-vms", resource_discovery_mode = "ReEvaluateCompliance" }
      linux-vms   = { policy_definition_reference_id = "deploy-mde-linux-vms", resource_discovery_mode = "ReEvaluateCompliance" }
    }
  }
}
```

- **The identity does the work.** The task deploys or modifies as the assignment's managed identity,
  so the assignment needs `identity`, and `identity_role_definition_ids` with the roles the
  definition's `roleDefinitionIds` list. The module grants them before it creates the task. A new role
  can take some minutes to reach Azure Policy, so a task created in the same apply as its assignment
  can fail some deployments; give it a new key to run it again.
- **It runs once, when it is created.** Terraform keeps it as a record of that run. To run one again,
  give it a new key or `name`, which replaces it. Removing it deletes the record, not what it deployed.
- **What it acts on.** By default (`ExistingNonCompliant`) a task acts on what the last compliance scan
  found, and a new assignment has not been scanned yet. At a subscription, resource group or resource,
  `resource_discovery_mode = "ReEvaluateCompliance"` scans first. Azure does not take that setting at
  a management group, and the plan says so: there, add the task in a later apply, once the assignment's
  compliance results are in.
- **An initiative needs the member.** `policy_definition_reference_id` names the member to remediate,
  and Azure requires it for an initiative and takes none for a single definition; the plan fails on
  either mistake.
- **The rest is Azure's.** `location_filters`, `failure_percentage` (0 to 1), `parallel_deployments`
  and `resource_count` pass straight through. `name` defaults to the assignment's Azure name and the
  key, with anything but letters, digits, '.', '_' and '-' made a hyphen, and a stable hash past 64
  characters. The `remediation_ids` output lists each task by `"<assignment key>|<remediation key>"`.

## Upgrading from 4.x

5.0.0 changes no resource address, so an upgrade plans no replacements. Two things can stop a 4.x
configuration from planning:

- `activity_log_profile` is gone. Legacy log profiles stopped accepting new profiles in September 2025
  and were converted to diagnostic settings on 15 September 2026, so the policy now points at a
  retired feature. Use `activity_log_to_workspace` (DeployIfNotExists, with `logAnalytics` set to the
  workspace's resource id), which sends the Activity Log through a subscription diagnostic setting.
- An attribute the module does not read now fails the plan (see above). Fix the name it reports.

5.1.0 adds [remediation tasks](#remediation-tasks), which nothing creates unless an assignment sets
`remediations`.

Everything else is new and off by default: the policy library, the compliance packs and deploying
initiatives,
`definition_management_group_id` (the guardrail packs' definitions still go to the subscription
unless it is set), `timeouts`, `version` on initiative members, and `kind` on override selectors.

5.0.0 and 5.1.0 still required azurerm 4; 5.2.0 is the first release to require azurerm 5.

## Usage

```hcl
module "policy" {
  source  = "libre-devops/policy/azurerm"
  version = "~> 5.2"

  scope_id = "/subscriptions/00000000-0000-0000-0000-000000000000"

  baseline_policies = {
    # Required-parameter entries.
    allowed_locations = {
      parameters = { listOfAllowedLocations = ["uksouth", "ukwest"] }
    }

    # Curated defaults: hard guardrails arrive as Deny.
    storage_deny_public_access = {}
    storage_secure_transfer    = {}
    keyvault_soft_delete       = {}

    # Fixed-Deny tag policy: starts in DoNotEnforce, escalate when ready.
    require_tag_on_resources = {
      parameters = { tagName = "CostCentre" }
      enforce    = true
    }

    # Broad audit coverage via the MCSB initiative, and a compliance pack.
    mcsb            = {}
    cis_azure_3_0_0 = {}
  }

  # Every definition and initiative JSON file under policies/ is created.
  policy_library_path = "${path.root}/policies"

  # The engine: anything custom.
  policy_definitions = {
    approved-providers = {
      display_name = "Approved resource providers"
      mode         = "Indexed"
      policy_rule  = file("${path.module}/policies/approved-providers.json")
    }
  }

  policy_assignments = {
    approved-providers = {
      definition_key = "approved-providers"
      parameters     = { approvedProviders = ["Microsoft.Storage", "Microsoft.Network"] }
    }
  }

  policy_exemptions = {
    legacy-rg = {
      baseline_key       = "storage_deny_public_access"
      scope_id           = "/subscriptions/00000000-0000-0000-0000-000000000000/resourceGroups/rg-legacy"
      exemption_category = "Waiver"
      expires_on         = "2027-01-01T00:00:00Z"
    }
  }
}
```

## Examples

- [`examples/minimal`](./examples/minimal) - three guardrails at resource group scope, including a
  one-line override of a curated default (soft delete softened to Audit) and the computed-scope
  `scope_type` pattern.
- [`examples/complete`](./examples/complete) - the full surface: the baseline with parameters, effect
  and enforcement overrides, the identity-bearing Modify policy with its automatic role grant, the
  MCSB initiative and a compliance pack, a policy library folder (a custom definition and an
  initiative pairing it with a built-in), custom definitions (one from a versioned .json file, one
  inline HCL), a custom initiative, engine assignments with non-compliance messages, overrides, and
  resource selectors, exemptions targeting baseline and engine assignments, and the NSP guardrails
  pinned to a real network security perimeter. Everything is scoped to a disposable resource group,
  so the Deny effects govern nothing but the example itself.

## Terraform policy

The `.policy.hcl` files in [`policies`](./policies) are
[Terraform policies](https://developer.hashicorp.com/terraform/policy) for the resources this module
manages. In an HCP Terraform or Terraform Enterprise policy set they check every plan, whichever
module or resource block a resource comes from.

| Policy | Resource | What it asks for |
|--------|----------|------------------|
| `assignment_enforced` | `azurerm_management_group_policy_assignment` | Set enforce to true, so that Azure Policy acts on new and changed resources and does not only report on them. Ignore this while a policy is being rolled out, or where it is only there to report. |
| `assignment_enforced` | `azurerm_subscription_policy_assignment` | Set enforce to true, so that Azure Policy acts on new and changed resources and does not only report on them. Ignore this while a policy is being rolled out, or where it is only there to report. |
| `assignment_enforced` | `azurerm_resource_group_policy_assignment` | Set enforce to true, so that Azure Policy acts on new and changed resources and does not only report on them. Ignore this while a policy is being rolled out, or where it is only there to report. |
| `assignment_enforced` | `azurerm_resource_policy_assignment` | Set enforce to true, so that Azure Policy acts on new and changed resources and does not only report on them. Ignore this while a policy is being rolled out, or where it is only there to report. |
| `waiver_expires` | `azurerm_management_group_policy_exemption` | Set `expires_on` to a review date, so that the waiver ends by itself instead of becoming permanent. Use the Mitigated category when the policy's aim is met another way. |
| `waiver_expires` | `azurerm_subscription_policy_exemption` | Set `expires_on` to a review date, so that the waiver ends by itself instead of becoming permanent. Use the Mitigated category when the policy's aim is met another way. |
| `waiver_expires` | `azurerm_resource_group_policy_exemption` | Set `expires_on` to a review date, so that the waiver ends by itself instead of becoming permanent. Use the Mitigated category when the policy's aim is met another way. |
| `waiver_expires` | `azurerm_resource_policy_exemption` | Set `expires_on` to a review date, so that the waiver ends by itself instead of becoming permanent. Use the Mitigated category when the policy's aim is met another way. |

They warn and never stop a run, and the module works the same without them. To use them, copy those
files at a release tag into the repository behind your policy set, and raise `enforcement_level` on
the ones that should stop a run. They need Terraform 1.17 or later. `just policy` checks them with
[`tfpolicy`](https://developer.hashicorp.com/terraform/policy/install), and the
[Terraform policy standards](https://libredevops.org/docs/documents/terraform-policy-standards) say how
they are written.

## Developing

Local work needs **PowerShell 7+** and **[`just`](https://github.com/casey/just)**, because the recipes
wrap the [LibreDevOpsHelpers](https://www.powershellgallery.com/packages/LibreDevOpsHelpers)
PowerShell module (the same engine the `libre-devops/terraform-azure` action runs in CI). Install
just with `brew install just`, or `uv tool add rust-just` then `uv run just <recipe>`.

Run `just` to list recipes: `just update-ldo-pwsh` (install or force-update LibreDevOpsHelpers from
PSGallery), `just validate`, `just scan` (Trivy only), `just pwsh-analyze` (PSScriptAnalyzer only),
`just schema-coverage` (every argument of every provider resource is set, or listed with a reason in
`.schema-coverage.yaml`), `just plan`, `just apply`, `just destroy`, `just e2e`, `just test`,
`just policy` (the Terraform policies and their tests; needs tfpolicy), and `just docs` (the
plan/apply/destroy recipes mirror the action, including the storage firewall dance; `just e2e`
applies an example then always destroys it, defaulting to `minimal`, so nothing is left running).
Releasing is also `just`: `just increment-release [patch|minor|major]` bumps, tags, and publishes a
GitHub release, and the Terraform Registry picks up the tag.

## Security scan exceptions

This module is scanned with [Trivy](https://github.com/aquasecurity/trivy); HIGH and CRITICAL
findings fail the build. Any waiver is a deliberate, reviewed decision, never a way to quiet a
finding that should be fixed. Waivers live in [`.trivyignore.yaml`](./.trivyignore.yaml) (the
machine-applied source of truth, passed to Trivy with `--ignorefile`) and are mirrored in a table
here so the reason is auditable.

There are currently **no exceptions**: the module and its examples scan clean. The module's whole
purpose is to raise the security posture of a scope, so there is nothing to waive.

To add an exception: add an entry to `.trivyignore.yaml` (`id`, optional `paths` to scope it, and a
`statement` recording why), then add a matching row here recording the reason. Both the file and
the table are reviewed in the pull request.

## Reference

The Requirements, Providers, Inputs, Outputs, and Resources below are generated by `terraform-docs`.
