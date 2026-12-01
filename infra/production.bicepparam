using './main.bicep'

param environmentName = 'production'
param registryName = readEnvironmentVariable('ACR_NAME', 'shipyardregistry')
param registryResourceGroup = 'rg-shipyard-shared'
param image = readEnvironmentVariable('IMAGE', 'shipyardregistry.azurecr.io/shipyard-service:bootstrap')

// always at least one warm replica: no cold start for real users
param minReplicas = 1
param maxReplicas = 5
