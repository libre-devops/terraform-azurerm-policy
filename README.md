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

<!-- BEGIN_TF_DOCS -->
## Requirements

| Name | Version |
| ---- | ------- |
| <a name="requirement_terraform"></a> [terraform](#requirement\_terraform) | >= 1.17.0, < 2.0.0 |
| <a name="requirement_azurerm"></a> [azurerm](#requirement\_azurerm) | >= 5.0.0, < 6.0.0 |

## Providers

| Name | Version |
| ---- | ------- |
| <a name="provider_azurerm"></a> [azurerm](#provider\_azurerm) | >= 5.0.0, < 6.0.0 |
| <a name="provider_terraform"></a> [terraform](#provider\_terraform) | n/a |

## Modules

No modules.

## Resources

| Name | Type |
| ---- | ---- |
| [azurerm_management_group_policy_assignment.this](https://registry.terraform.io/providers/hashicorp/azurerm/latest/docs/resources/management_group_policy_assignment) | resource |
| [azurerm_management_group_policy_exemption.this](https://registry.terraform.io/providers/hashicorp/azurerm/latest/docs/resources/management_group_policy_exemption) | resource |
| [azurerm_management_group_policy_remediation.this](https://registry.terraform.io/providers/hashicorp/azurerm/latest/docs/resources/management_group_policy_remediation) | resource |
| [azurerm_management_group_policy_set_definition.this](https://registry.terraform.io/providers/hashicorp/azurerm/latest/docs/resources/management_group_policy_set_definition) | resource |
| [azurerm_policy_definition.this](https://registry.terraform.io/providers/hashicorp/azurerm/latest/docs/resources/policy_definition) | resource |
| [azurerm_policy_set_definition.this](https://registry.terraform.io/providers/hashicorp/azurerm/latest/docs/resources/policy_set_definition) | resource |
| [azurerm_resource_group_policy_assignment.this](https://registry.terraform.io/providers/hashicorp/azurerm/latest/docs/resources/resource_group_policy_assignment) | resource |
| [azurerm_resource_group_policy_exemption.this](https://registry.terraform.io/providers/hashicorp/azurerm/latest/docs/resources/resource_group_policy_exemption) | resource |
| [azurerm_resource_group_policy_remediation.this](https://registry.terraform.io/providers/hashicorp/azurerm/latest/docs/resources/resource_group_policy_remediation) | resource |
| [azurerm_resource_policy_assignment.this](https://registry.terraform.io/providers/hashicorp/azurerm/latest/docs/resources/resource_policy_assignment) | resource |
| [azurerm_resource_policy_exemption.this](https://registry.terraform.io/providers/hashicorp/azurerm/latest/docs/resources/resource_policy_exemption) | resource |
| [azurerm_resource_policy_remediation.this](https://registry.terraform.io/providers/hashicorp/azurerm/latest/docs/resources/resource_policy_remediation) | resource |
| [azurerm_role_assignment.policy_identity](https://registry.terraform.io/providers/hashicorp/azurerm/latest/docs/resources/role_assignment) | resource |
| [azurerm_subscription_policy_assignment.this](https://registry.terraform.io/providers/hashicorp/azurerm/latest/docs/resources/subscription_policy_assignment) | resource |
| [azurerm_subscription_policy_exemption.this](https://registry.terraform.io/providers/hashicorp/azurerm/latest/docs/resources/subscription_policy_exemption) | resource |
| [azurerm_subscription_policy_remediation.this](https://registry.terraform.io/providers/hashicorp/azurerm/latest/docs/resources/subscription_policy_remediation) | resource |
| [terraform_data.library_guard](https://registry.terraform.io/providers/hashicorp/terraform/latest/docs/resources/data) | resource |

## Inputs

| Name | Description | Type | Default | Required |
| ---- | ----------- | ---- | ------- | :------: |
| <a name="input_baseline_display_name_prefix"></a> [baseline\_display\_name\_prefix](#input\_baseline\_display\_name\_prefix) | Branding prepended to every module-authored assignment display name (the baseline and all guardrail packs) so they are recognisable in the portal. Set null for no branding. | `string` | `"[LibreDevOps]"` | no |
| <a name="input_baseline_non_compliance_message"></a> [baseline\_non\_compliance\_message](#input\_baseline\_non\_compliance\_message) | Non-compliance message for every module-authored assignment (the baseline and all guardrail packs). The literal token {policy} is replaced with the policy display name; when platform\_contact\_email is set, a contact sentence is appended automatically. | `string` | `"You have tried to do an action that is blocked. You cannot do this: {policy}."` | no |
| <a name="input_baseline_policies"></a> [baseline\_policies](#input\_baseline\_policies) | The curated baseline: which catalog policies to assign, keyed by catalog key (see catalog.tf; the<br/>baseline\_catalog\_keys output lists every key). An empty object {} accepts the entry's curated<br/>defaults. Optional attributes per entry:<br/><br/>- effect (string): override the curated default effect (validated against the definition's allowed<br/>  effects; entries with a fixed effect accept no override).<br/>- parameters (object of plain values): definition parameters, merged over the catalog defaults.<br/>  Entries with required parameters (allowed\_locations, allowed\_vm\_skus, the tag policies, ...) must<br/>  set them here.<br/>- enforce (bool): override enforcement mode (the require-tag pair default to false, an audit-style<br/>  rollout for their fixed Deny effect).<br/>- scope\_id / scope\_type (string): assign at a different scope than the module default; set scope\_type<br/>  when that scope id is a computed value.<br/>- non\_compliance\_message (string): override the templated default message.<br/>- not\_scopes (list(string)): child scopes excluded from the assignment.<br/>- display\_name / description (string): override the derived text. | `any` | `{}` | no |
| <a name="input_definition_management_group_id"></a> [definition\_management\_group\_id](#input\_definition\_management\_group\_id) | Management group id (/providers/Microsoft.Management/managementGroups/<name>) where the<br/>module-authored definitions and initiatives are created: everything from policy\_library\_path, and the<br/>NSP, resource group lock, RBAC and NSG guardrail packs. Null (the default) creates them in the<br/>provider's subscription. Set it when those are assigned at a management group, because a definition<br/>must live at or above every scope it is assigned to. policy\_definitions and policy\_set\_definitions<br/>entries keep their own management\_group\_id. | `string` | `null` | no |
| <a name="input_location"></a> [location](#input\_location) | Azure region stamped on identity-bearing assignments (Modify / DeployIfNotExists policies require a located managed identity). Required when any baseline or engine assignment carries an identity. | `string` | `null` | no |
| <a name="input_nsg_guardrails"></a> [nsg\_guardrails](#input\_nsg\_guardrails) | Opt-in NSG hygiene; null (the default) creates nothing. Set to an object (empty {} is valid) to<br/>enable "nsg-permissive-inbound-rule": NSG security rules that Allow Inbound traffic with a<br/>wildcard destination port or a wildcard/Internet source are audited (or denied). The companion<br/>Conftest rego warns about the same shapes at plan time; this is the platform-side enforcement for<br/>everything that does not come through your pipelines.<br/><br/>Optional attributes: effect (Audit \| Deny \| Disabled, default Audit), definition\_name\_suffix. | `any` | `null` | no |
| <a name="input_nsp_guardrails"></a> [nsp\_guardrails](#input\_nsp\_guardrails) | Opt-in network security perimeter guardrails; null (the default) creates nothing. Set to an object<br/>(empty {} is valid) to enable:<br/><br/>- Always: "nsp-association-access-mode", a custom policy flagging NSP resource associations whose<br/>  access mode is not Enforced (Learning observes but does not block). Audit by default because<br/>  Learning is the sanctioned onboarding step; set access\_mode\_effect = "Deny" to hard-require<br/>  Enforced.<br/>- When approved\_perimeter\_ids is non-empty: "nsp-storage-perimeter-membership" and<br/>  "nsp-keyvault-perimeter-membership", AuditIfNotExists policies flagging storage accounts / key<br/>  vaults not associated with one of the approved perimeters. Narrow with require\_association\_for<br/>  (list of "storage\_account" / "key\_vault", default both).<br/><br/>Optional attributes: access\_mode\_effect (Audit \| Deny \| Disabled, default Audit),<br/>approved\_perimeter\_ids (list of perimeter resource ids), require\_association\_for,<br/>definition\_name\_suffix (appended to the definition names, since custom definitions are unique per<br/>subscription; set it when several module calls in one subscription enable these guardrails).<br/>Definitions are created at subscription scope; assignments land at the module scope\_id/scope\_type. | `any` | `null` | no |
| <a name="input_platform_contact_email"></a> [platform\_contact\_email](#input\_platform\_contact\_email) | Contact address appended to every module-authored non-compliance message ("Please contact <email> for more info."). Null (the default) appends nothing. | `string` | `null` | no |
| <a name="input_policy_assignments"></a> [policy\_assignments](#input\_policy\_assignments) | Policy assignments, keyed by assignment name. The target is exactly one of policy\_definition\_id (a<br/>full definition or initiative id, built-in or external), definition\_key, or set\_definition\_key (keys<br/>of this module call's custom definitions/sets, resolved for you). The scope type (management group,<br/>subscription, resource group, or resource) is detected from the effective scope\_id and routed to the<br/>matching azurerm resource; set scope\_type explicitly when the scope id is a computed value. Optional<br/>attributes per entry:<br/><br/>- scope\_id / scope\_type (string): defaults to the module scope.<br/>- parameters: plain values wrapped into the ARM assignment format for you, or a pre-rendered JSON<br/>  string passed through as-is.<br/>- display\_name, description, metadata, enforce (bool, default true), not\_scopes (list), location,<br/>  name (overrides the map key).<br/>- non\_compliance\_messages (list of { content, policy\_definition\_reference\_id }).<br/>- identity ({ type = SystemAssigned \| UserAssigned, identity\_ids }) with location for Modify /<br/>  DeployIfNotExists policies; identity\_role\_definition\_ids (list of role definition GUIDs, from the<br/>  policy definition's roleDefinitionIds) grants the identity those roles at the assignment scope.<br/>- overrides (list of { value, selectors = [{ kind, in, not\_in }] }, kind being<br/>  policyDefinitionReferenceId to override chosen members of an initiative) and resource\_selectors<br/>  (list of { name, selectors = [{ kind, in, not\_in }] }).<br/>- remediations (map of remediation tasks, keyed by a short name): each brings the resources that<br/>  already break a DeployIfNotExists or Modify policy into line, once, when it is created. Each takes<br/>  policy\_definition\_reference\_id (the initiative member to remediate, which Azure requires for an<br/>  initiative), location\_filters (list), failure\_percentage (0 to 1), parallel\_deployments and<br/>  resource\_count (whole numbers from 1), resource\_discovery\_mode (ExistingNonCompliant or<br/>  ReEvaluateCompliance; not at management group scope, where Azure does not take it) and name<br/>  (letters, digits, '.', '\_' and '-', at most 64; defaults to "<assignment name>-<key>"). | `any` | `{}` | no |
| <a name="input_policy_definitions"></a> [policy\_definitions](#input\_policy\_definitions) | Custom policy definitions, keyed by definition name. Attributes per entry:<br/><br/>- display\_name (string, required).<br/>- policy\_rule (required): the rule as an HCL object (encoded for you) or a pre-rendered JSON string,<br/>  so a rule can live inline or in a versioned .json file loaded with file().<br/>- mode (string): All (default), Indexed, or a resource-provider data-plane mode.<br/>- parameters / metadata: HCL object or JSON string.<br/>- description (string), name (string, overrides the map key), management\_group\_id (string, defines at<br/>  a management group instead of the subscription). | `any` | `{}` | no |
| <a name="input_policy_exemptions"></a> [policy\_exemptions](#input\_policy\_exemptions) | Policy exemptions, keyed by exemption name. The exempted assignment is exactly one of<br/>policy\_assignment\_id (a full id), assignment\_key (a key of policy\_assignments), or baseline\_key (a key<br/>of baseline\_policies). scope\_id defaults to the module scope; the scope type is detected and routed to<br/>the matching azurerm resource (set scope\_type when the scope id is computed). Optional attributes per<br/>entry:<br/><br/>- exemption\_category (Waiver or Mitigated, default Waiver), expires\_on (RFC3339; Waivers warn without<br/>  one), display\_name, description, metadata, name (overrides the map key).<br/>- policy\_definition\_reference\_ids (list): exempt only specific members of an initiative. | `any` | `{}` | no |
| <a name="input_policy_library_include"></a> [policy\_library\_include](#input\_policy\_library\_include) | Names of the definitions and initiatives to create from policy\_library\_path. The library's own<br/>definitions that a named initiative is made of come with it. Null (the default) creates everything in<br/>the folder. A name the folder does not have fails the plan. | `set(string)` | `null` | no |
| <a name="input_policy_library_name_suffix"></a> [policy\_library\_name\_suffix](#input\_policy\_library\_name\_suffix) | Appended to the Azure name of everything loaded from policy\_library\_path (the key, which assignments use, stays the file's name). Custom definitions are unique per subscription or management group, so set it when several module calls load the same library into one. | `string` | `""` | no |
| <a name="input_policy_library_path"></a> [policy\_library\_path](#input\_policy\_library\_path) | A folder of policy definition and initiative files, each in the JSON Azure itself uses: what the<br/>portal exports, what az policy definition show prints, and the Azure Landing Zones library's shape<br/>({ "name": ..., "properties": { ... } }). Every .json file below the folder, subfolders included, is<br/>created with no map entry: a file whose properties hold a policyRule is a definition, one whose<br/>properties hold policyDefinitions is an initiative, and anything else fails the plan naming the file.<br/><br/>The key is the file's name property, or the file name less .json when it has none, and assignments<br/>reference it with definition\_key or set\_definition\_key like any other. An initiative member whose<br/>policyDefinitionId ends in the name of a custom definition this module call creates (from the<br/>library, policy\_definitions or a guardrail pack) is pointed at that definition whatever scope the id<br/>names, so a file exported from another management group or tenant loads unchanged. Built-in ids and<br/>anything else pass through as written. The library is created at definition\_management\_group\_id.<br/>Typically "${path.root}/policies". | `string` | `null` | no |
| <a name="input_policy_set_definitions"></a> [policy\_set\_definitions](#input\_policy\_set\_definitions) | Custom initiatives (policy set definitions), keyed by set name. Attributes per entry:<br/><br/>- display\_name (string, required).<br/>- policy\_definition\_references (list, required): each reference sets exactly one of<br/>  policy\_definition\_id (full id, built-in or external) or definition\_key (a key of policy\_definitions<br/>  in this module call, resolved for you), plus optional parameter\_values (HCL object or JSON string),<br/>  reference\_id, policy\_group\_names, and version (the member definition's version, such as 1.*.*, for a<br/>  built-in that has versions).<br/>- policy\_definition\_groups (list): name (required), display\_name, category, description,<br/>  additional\_metadata\_resource\_id.<br/>- parameters / metadata: HCL object or JSON string.<br/>- description (string), name (string, overrides the map key), management\_group\_id (string). | `any` | `{}` | no |
| <a name="input_rbac_guardrails"></a> [rbac\_guardrails](#input\_rbac\_guardrails) | Opt-in RBAC governance; null (the default) creates nothing. Set to an object with<br/>approved\_role\_definition\_ids (role definition GUIDs, for example the output of<br/>az role definition list) to enable "rbac-approved-principal-roles": role assignments granting a<br/>role OUTSIDE the approved list to the covered principal types are audited (or denied). This is<br/>the policy answer to roles quietly accumulating on service principals and managed identities.<br/><br/>Optional attributes: principal\_types (default ["ServicePrincipal"]; add "User" and "Group" to<br/>cover humans too), effect (Audit \| Deny \| Disabled, default Audit; move to Deny once the audit is<br/>quiet), definition\_name\_suffix. Remember the policy sees role definition IDS, so approved custom<br/>roles must be listed by their full GUID as well. | `any` | `null` | no |
| <a name="input_rg_lock_guardrails"></a> [rg\_lock\_guardrails](#input\_rg\_lock\_guardrails) | Opt-in resource group lock guardrails; null (the default) creates nothing. Set to an object<br/>(empty {} is valid) to enable a DeployIfNotExists policy that keeps a management lock on resource<br/>groups carrying a business-criticality tag: ReadOnly where the tag holds one of<br/>readonly\_tag\_values (default ["Critical"]) and CanNotDelete where it holds one of<br/>cannotdelete\_tag\_values (default ["Production"]).<br/><br/>Optional attributes: tag\_name (default "BusinessLevel"), readonly\_tag\_values,<br/>cannotdelete\_tag\_values (set either to [] to drop that half), effect (DeployIfNotExists \|<br/>AuditIfNotExists \| Disabled, default DeployIfNotExists; AuditIfNotExists reports the missing lock<br/>without creating it), lock\_notes (the note stamped on created locks), and definition\_name\_suffix<br/>(custom definitions are unique per subscription; set it when several module calls in one<br/>subscription enable this guardrail).<br/><br/>The DeployIfNotExists remediation runs as a system-assigned identity granted User Access<br/>Administrator at the assignment scope (locks live under Microsoft.Authorization); that grant is<br/>created only alongside the assignment. Remember locks cut both ways: a ReadOnly lock blocks<br/>PUT/PATCH/DELETE on everything in the group, including your own pipelines, and Terraform destroys<br/>of locked groups fail until the lock is removed by someone with lock-write rights. | `any` | `null` | no |
| <a name="input_scope_id"></a> [scope\_id](#input\_scope\_id) | The default scope assignments and exemptions attach to when an entry does not set its own scope\_id: a<br/>management group id (/providers/Microsoft.Management/managementGroups/<name>), a subscription id<br/>(/subscriptions/<guid>), a resource group id, or a single resource id. Required when baseline\_policies<br/>is used; optional when every engine entry carries its own scope. | `string` | `null` | no |
| <a name="input_scope_type"></a> [scope\_type](#input\_scope\_type) | Explicit scope type for scope\_id: management\_group, subscription, resource\_group, or resource. Usually<br/>unnecessary (the type is detected from the scope string), but REQUIRED when scope\_id is a computed<br/>value (for example a resource group id from a resource created in the same plan), because Terraform<br/>cannot inspect an unknown string to route the assignment. Entries can override with their own<br/>scope\_type alongside their own scope\_id. | `string` | `null` | no |
| <a name="input_timeouts"></a> [timeouts](#input\_timeouts) | Timeouts for every resource's create, read, update and delete, as Go durations such as 30m. Unset keys use the provider's defaults (role assignments take no update timeout). | <pre>object({<br/>    create = optional(string)<br/>    delete = optional(string)<br/>    read   = optional(string)<br/>    update = optional(string)<br/>  })</pre> | `{}` | no |

## Outputs

| Name | Description |
| ---- | ----------- |
| <a name="output_baseline_assignment_ids"></a> [baseline\_assignment\_ids](#output\_baseline\_assignment\_ids) | Map of baseline catalog key to assignment id (the baseline slice of policy\_assignment\_ids, bare keys). |
| <a name="output_baseline_catalog_keys"></a> [baseline\_catalog\_keys](#output\_baseline\_catalog\_keys) | Every key the curated baseline catalog offers, so callers can discover what baseline\_policies accepts. |
| <a name="output_identity_role_assignment_ids"></a> [identity\_role\_assignment\_ids](#output\_identity\_role\_assignment\_ids) | Map of "<assignment key>\|<role guid>" to the role assignment id granted to that policy assignment's managed identity. |
| <a name="output_policy_assignment_ids"></a> [policy\_assignment\_ids](#output\_policy\_assignment\_ids) | Map of internal assignment key ("baseline\|<key>" / "custom\|<key>") to assignment id. |
| <a name="output_policy_assignment_ids_zipmap"></a> [policy\_assignment\_ids\_zipmap](#output\_policy\_assignment\_ids\_zipmap) | Map of internal assignment key to { name, id }, for easy composition with other modules. |
| <a name="output_policy_assignments"></a> [policy\_assignments](#output\_policy\_assignments) | All assignments across the four scope types, keyed "baseline\|<key>" or "custom\|<key>": id, name, scope, scope type, display name, enforcement, and identity principal (null when the assignment has no identity). |
| <a name="output_policy_definition_ids"></a> [policy\_definition\_ids](#output\_policy\_definition\_ids) | Map of custom definition key to definition id. |
| <a name="output_policy_definitions"></a> [policy\_definitions](#output\_policy\_definitions) | The custom policy definitions, keyed by input key. Full resource objects. |
| <a name="output_policy_exemptions"></a> [policy\_exemptions](#output\_policy\_exemptions) | All exemptions across the four scope types, keyed by input key: id, name, category, and the exempted assignment id. |
| <a name="output_policy_library"></a> [policy\_library](#output\_policy\_library) | What policy\_library\_path loaded: each definition and initiative key (usable as definition\_key or set\_definition\_key) and the file it came from, relative to the library folder. |
| <a name="output_policy_set_definition_ids"></a> [policy\_set\_definition\_ids](#output\_policy\_set\_definition\_ids) | Map of custom initiative key to set definition id. |
| <a name="output_policy_set_definitions"></a> [policy\_set\_definitions](#output\_policy\_set\_definitions) | The custom initiatives (subscription and management-group scoped), keyed by input key. Curated projection, the same shape at either scope. |
| <a name="output_remediation_ids"></a> [remediation\_ids](#output\_remediation\_ids) | Map of "<assignment key>\|<remediation key>" to the id of each remediation task a policy\_assignments entry's remediations made, at whichever scope it runs. |
<!-- END_TF_DOCS -->
