terraform {
  required_version = "~> 1.17.0"

  required_providers {
    azurerm = {
      source  = "hashicorp/azurerm"
      version = "~> 5.0"
    }
  }
}

provider "azurerm" {
  features {}
  subscription_id     = var.subscription_id
  storage_use_azuread = true
}

variable "subscription_id" { type = string }
variable "github_login" { type = string }
variable "github_owner_id" { type = string }
variable "github_repo_id" { type = string }

variable "location" {
  type    = string
  default = "westeurope"
}

data "azurerm_client_config" "current" {}

locals {
  repo = "repo:${var.github_login}@${var.github_owner_id}/gha-azure-lab@${var.github_repo_id}"
}

# Osobna grupa na state i tożsamości, pipeline nie może jej zmieniać
resource "azurerm_resource_group" "state" {
  name     = "gha-lab-tfstate-rg"
  location = var.location
}

# Grupa, w której pipeline będzie pracował
resource "azurerm_resource_group" "lab" {
  name     = "gha-lab-rg"
  location = var.location
}

resource "azurerm_storage_account" "state" {
  name                      = "ghalab${substr(md5(data.azurerm_client_config.current.subscription_id), 0, 10)}"
  resource_group_name       = azurerm_resource_group.state.name
  location                  = azurerm_resource_group.state.location
  account_tier              = "Standard"
  account_replication_type  = "LRS"
  shared_access_key_enabled = false

  blob_properties {
    versioning_enabled = true
    delete_retention_policy {
      days = 7
    }
  }
}

resource "azurerm_storage_container" "tfstate" {
  name               = "tfstate"
  storage_account_id = azurerm_storage_account.state.id
}

resource "azurerm_user_assigned_identity" "plan" {
  name                = "id-gha-plan"
  resource_group_name = azurerm_resource_group.state.name
  location            = azurerm_resource_group.state.location
}

resource "azurerm_user_assigned_identity" "apply" {
  name                = "id-gha-apply"
  resource_group_name = azurerm_resource_group.state.name
  location            = azurerm_resource_group.state.location
}

# "Ufaj tokenom GitHuba z tego repo"
resource "azurerm_federated_identity_credential" "plan" {
  name                      = "github-pr"
  user_assigned_identity_id = azurerm_user_assigned_identity.plan.id
  audience                  = ["api://AzureADTokenExchange"]
  issuer                    = "https://token.actions.githubusercontent.com"
  subject                   = "${local.repo}:pull_request"
}

resource "azurerm_federated_identity_credential" "plan_main" {
  name                      = "github-main"
  user_assigned_identity_id = azurerm_user_assigned_identity.plan.id
  audience                  = ["api://AzureADTokenExchange"]
  issuer                    = "https://token.actions.githubusercontent.com"
  subject                   = "${local.repo}:ref:refs/heads/main"
}

resource "azurerm_federated_identity_credential" "apply" {
  name                      = "github-prod"
  user_assigned_identity_id = azurerm_user_assigned_identity.apply.id
  audience                  = ["api://AzureADTokenExchange"]
  issuer                    = "https://token.actions.githubusercontent.com"
  subject                   = "${local.repo}:environment:prod"
}

# Uprawnienia
resource "azurerm_role_assignment" "plan_rg" {
  scope                = azurerm_resource_group.lab.id
  role_definition_name = "Reader"
  principal_id         = azurerm_user_assigned_identity.plan.principal_id
}

resource "azurerm_role_assignment" "plan_state" {
  scope                = azurerm_storage_container.tfstate.id
  role_definition_name = "Storage Blob Data Reader"
  principal_id         = azurerm_user_assigned_identity.plan.principal_id
}

resource "azurerm_role_assignment" "apply_rg" {
  scope                = azurerm_resource_group.lab.id
  role_definition_name = "Contributor"
  principal_id         = azurerm_user_assigned_identity.apply.principal_id
}

resource "azurerm_role_assignment" "apply_state" {
  scope                = azurerm_storage_container.tfstate.id
  role_definition_name = "Storage Blob Data Contributor"
  principal_id         = azurerm_user_assigned_identity.apply.principal_id
}

resource "azurerm_role_assignment" "me_state" {
  scope                = azurerm_storage_container.tfstate.id
  role_definition_name = "Storage Blob Data Contributor"
  principal_id         = data.azurerm_client_config.current.object_id
}

output "tenant_id" { value = data.azurerm_client_config.current.tenant_id }
output "subscription_id" { value = data.azurerm_client_config.current.subscription_id }
output "plan_client_id" { value = azurerm_user_assigned_identity.plan.client_id }
output "apply_client_id" { value = azurerm_user_assigned_identity.apply.client_id }
output "state_storage_account" { value = azurerm_storage_account.state.name }