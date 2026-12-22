terraform {
  required_version = "~> 1.17.0"

  required_providers {
    azurerm = {
      source  = "hashicorp/azurerm"
      version = "~> 5.0"
    }
  }

  backend "azurerm" {
    container_name   = "tfstate"
    key              = "infra.tfstate"
    use_oidc         = true
    use_azuread_auth = true
  }
}