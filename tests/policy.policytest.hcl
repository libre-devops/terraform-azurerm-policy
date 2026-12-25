policytest {
  targets = ["policy.policy.hcl"]
}

resource "azurerm_management_group_policy_assignment" "enforced" {
  attrs = {
    enforce = true
  }
}

resource "azurerm_management_group_policy_assignment" "report_only" {
  expect_failure = true
  attrs = {
    enforce = false
  }
}

# What the module builds when only the required inputs are given.
resource "azurerm_subscription_policy_assignment" "module_defaults" {
  attrs = {
    enforce = true
  }
}

resource "azurerm_subscription_policy_assignment" "report_only" {
  expect_failure = true
  attrs = {
    enforce = false
  }
}

resource "azurerm_resource_group_policy_assignment" "enforced" {
  attrs = {
    enforce = true
  }
}

resource "azurerm_resource_group_policy_assignment" "report_only" {
  expect_failure = true
  attrs = {
    enforce = false
  }
}

resource "azurerm_resource_policy_assignment" "enforced" {
  attrs = {
    enforce = true
  }
}

resource "azurerm_resource_policy_assignment" "report_only" {
  expect_failure = true
  attrs = {
    enforce = false
  }
}

resource "azurerm_management_group_policy_exemption" "waiver_with_an_end" {
  attrs = {
    exemption_category = "Waiver"
    expires_on         = "2027-01-01T00:00:00Z"
  }
}

resource "azurerm_management_group_policy_exemption" "mitigated_for_good" {
  attrs = {
    exemption_category = "Mitigated"
    expires_on         = null
  }
}

resource "azurerm_management_group_policy_exemption" "waiver_for_good" {
  expect_failure = true
  attrs = {
    exemption_category = "Waiver"
    expires_on         = null
  }
}

# The same waiver once it exists.
resource "azurerm_management_group_policy_exemption" "waiver_for_good_and_applied" {
  expect_failure = true
  attrs = {
    exemption_category = "Waiver"
    expires_on         = ""
  }
}

resource "azurerm_subscription_policy_exemption" "waiver_with_an_end" {
  attrs = {
    exemption_category = "Waiver"
    expires_on         = "2027-01-01T00:00:00Z"
  }
}

resource "azurerm_subscription_policy_exemption" "mitigated_for_good" {
  attrs = {
    exemption_category = "Mitigated"
    expires_on         = null
  }
}

resource "azurerm_subscription_policy_exemption" "waiver_for_good" {
  expect_failure = true
  attrs = {
    exemption_category = "Waiver"
    expires_on         = null
  }
}

# The same waiver once it exists.
resource "azurerm_subscription_policy_exemption" "waiver_for_good_and_applied" {
  expect_failure = true
  attrs = {
    exemption_category = "Waiver"
    expires_on         = ""
  }
}

resource "azurerm_resource_group_policy_exemption" "waiver_with_an_end" {
  attrs = {
    exemption_category = "Waiver"
    expires_on         = "2027-01-01T00:00:00Z"
  }
}

resource "azurerm_resource_group_policy_exemption" "mitigated_for_good" {
  attrs = {
    exemption_category = "Mitigated"
    expires_on         = null
  }
}

resource "azurerm_resource_group_policy_exemption" "waiver_for_good" {
  expect_failure = true
  attrs = {
    exemption_category = "Waiver"
    expires_on         = null
  }
}

# The same waiver once it exists.
resource "azurerm_resource_group_policy_exemption" "waiver_for_good_and_applied" {
  expect_failure = true
  attrs = {
    exemption_category = "Waiver"
    expires_on         = ""
  }
}

resource "azurerm_resource_policy_exemption" "waiver_with_an_end" {
  attrs = {
    exemption_category = "Waiver"
    expires_on         = "2027-01-01T00:00:00Z"
  }
}

resource "azurerm_resource_policy_exemption" "mitigated_for_good" {
  attrs = {
    exemption_category = "Mitigated"
    expires_on         = null
  }
}

resource "azurerm_resource_policy_exemption" "waiver_for_good" {
  expect_failure = true
  attrs = {
    exemption_category = "Waiver"
    expires_on         = null
  }
}

# The same waiver once it exists.
resource "azurerm_resource_policy_exemption" "waiver_for_good_and_applied" {
  expect_failure = true
  attrs = {
    exemption_category = "Waiver"
    expires_on         = ""
  }
}
