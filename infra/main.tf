provider "azurerm" {
  features {}
}

variable "location" {
  type    = string
  default = "westeurope"
}

resource "azurerm_resource_group" "lab" {
  name     = "gha-lab-rg"
  location = var.location
}
