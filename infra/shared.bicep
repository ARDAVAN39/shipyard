// Resources shared by all environments. Deployed once, into its own resource group:
//   az group create --name rg-shipyard-shared --location westeurope
//   az deployment group create --resource-group rg-shipyard-shared --template-file infra/shared.bicep \
//     --parameters registryName=<globally unique name>

@description('Globally unique name of the container registry: 5-50 letters and digits.')
@minLength(5)
@maxLength(50)
param registryName string

param location string = resourceGroup().location

// One registry for every environment: the image tested in staging is the exact image promoted to
// production, never a rebuild.
resource registry 'Microsoft.ContainerRegistry/registries@2023-07-01' = {
  name: registryName
  location: location
  sku: {
    name: 'Basic'
  }
  properties: {
    // pulls use managed identities and the pipeline signs in with Entra ID; no shared admin password
    adminUserEnabled: false
  }
}

output loginServer string = registry.properties.loginServer
