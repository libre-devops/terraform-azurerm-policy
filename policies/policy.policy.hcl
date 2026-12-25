# This module's defaults for Azure Policy: an assignment is enforced, and a waiver ends. In an HCP Terraform or
# Terraform Enterprise policy set they check every azurerm_<scope>_policy_assignment and azurerm_<scope>_policy_exemption
# in a plan, where <scope> is management_group, subscription, resource_group or resource, whoever wrote it.
policy {
  required_providers {
    azurerm = {
      source  = "hashicorp/azurerm"
      version = ">= 5.0.0, < 6.0.0"
    }
  }
}

resource_policy "azurerm_management_group_policy_assignment" "assignment_enforced" {
  enforcement_level = "advisory"

  enforce {
    condition     = attrs.enforce == true
    error_message = "Set enforce to true, so that Azure Policy acts on new and changed resources and does not only report on them. Ignore this while a policy is being rolled out, or where it is only there to report."
  }
}

resource_policy "azurerm_subscription_policy_assignment" "assignment_enforced" {
  enforcement_level = "advisory"

  enforce {
    condition     = attrs.enforce == true
    error_message = "Set enforce to true, so that Azure Policy acts on new and changed resources and does not only report on them. Ignore this while a policy is being rolled out, or where it is only there to report."
  }
}

resource_policy "azurerm_resource_group_policy_assignment" "assignment_enforced" {
  enforcement_level = "advisory"

  enforce {
    condition     = attrs.enforce == true
    error_message = "Set enforce to true, so that Azure Policy acts on new and changed resources and does not only report on them. Ignore this while a policy is being rolled out, or where it is only there to report."
  }
}

resource_policy "azurerm_resource_policy_assignment" "assignment_enforced" {
  enforcement_level = "advisory"

  enforce {
    condition     = attrs.enforce == true
    error_message = "Set enforce to true, so that Azure Policy acts on new and changed resources and does not only report on them. Ignore this while a policy is being rolled out, or where it is only there to report."
  }
}

resource_policy "azurerm_management_group_policy_exemption" "waiver_expires" {
  enforcement_level = "advisory"

  locals {
    # An exemption without an end reads back with an empty string.
    expires = attrs.expires_on != null && attrs.expires_on != ""
  }

  enforce {
    condition     = core::anytrue([attrs.exemption_category == "Mitigated", local.expires])
    error_message = "Set expires_on to a review date, so that the waiver ends by itself instead of becoming permanent. Use the Mitigated category when the policy's aim is met another way."
  }
}

resource_policy "azurerm_subscription_policy_exemption" "waiver_expires" {
  enforcement_level = "advisory"

  locals {
    # An exemption without an end reads back with an empty string.
    expires = attrs.expires_on != null && attrs.expires_on != ""
  }

  enforce {
    condition     = core::anytrue([attrs.exemption_category == "Mitigated", local.expires])
    error_message = "Set expires_on to a review date, so that the waiver ends by itself instead of becoming permanent. Use the Mitigated category when the policy's aim is met another way."
  }
}

resource_policy "azurerm_resource_group_policy_exemption" "waiver_expires" {
  enforcement_level = "advisory"

  locals {
    # An exemption without an end reads back with an empty string.
    expires = attrs.expires_on != null && attrs.expires_on != ""
  }

  enforce {
    condition     = core::anytrue([attrs.exemption_category == "Mitigated", local.expires])
    error_message = "Set expires_on to a review date, so that the waiver ends by itself instead of becoming permanent. Use the Mitigated category when the policy's aim is met another way."
  }
}

resource_policy "azurerm_resource_policy_exemption" "waiver_expires" {
  enforcement_level = "advisory"

  locals {
    # An exemption without an end reads back with an empty string.
    expires = attrs.expires_on != null && attrs.expires_on != ""
  }

  enforce {
    condition     = core::anytrue([attrs.exemption_category == "Mitigated", local.expires])
    error_message = "Set expires_on to a review date, so that the waiver ends by itself instead of becoming permanent. Use the Mitigated category when the policy's aim is met another way."
  }
}
