provider "azurerm" {
  features {}
}

variable "location" {
  type    = string
  default = "westeurope"
}

data "azurerm_resource_group" "lab" {
  name = "gha-lab-rg"
}

resource "azurerm_user_assigned_identity" "app" {
  name                = "id-gha-lab-app"
  resource_group_name = data.azurerm_resource_group.lab.name
  location            = data.azurerm_resource_group.lab.location

  tags = {
    env = "lab"
  }
}