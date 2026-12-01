using './main.bicep'

param environmentName = 'staging'
param registryName = readEnvironmentVariable('ACR_NAME', 'shipyardregistry')
param registryResourceGroup = 'rg-shipyard-shared'
param image = readEnvironmentVariable('IMAGE', 'shipyardregistry.azurecr.io/shipyard-service:bootstrap')

// staging scales to zero when nobody uses it, so it costs almost nothing between releases
param minReplicas = 0
param maxReplicas = 2
