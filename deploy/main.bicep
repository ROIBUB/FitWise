// Deploys FitWise into rg-fitwise, using the existing environment in rg-superlee.
// The environment is only referenced, never modified.
param location string = 'belgiumcentral'
param environmentName string = 'superlee-belgium-env'
param environmentResourceGroup string = 'rg-superlee'
param image string
param ghcrUser string = 'ROIBUB'
@secure()
param ghcrToken string
@secure()
param databaseUrl string
@secure()
param jwtSecret string
@secure()
param geminiApiKey string = ''

resource env 'Microsoft.App/managedEnvironments@2024-03-01' existing = {
  name: environmentName
  scope: resourceGroup(environmentResourceGroup)
}

var hasGemini = !empty(geminiApiKey)

resource app 'Microsoft.App/containerApps@2024-03-01' = {
  name: 'fitwise'
  location: location
  properties: {
    managedEnvironmentId: env.id
    workloadProfileName: empty(env.properties.?workloadProfiles ?? []) ? null : 'Consumption'
    configuration: {
      activeRevisionsMode: 'Single'
      ingress: {
        external: true
        targetPort: 3000
        transport: 'auto'
        allowInsecure: false
      }
      registries: [
        { server: 'ghcr.io', username: ghcrUser, passwordSecretRef: 'ghcr-token' }
      ]
      secrets: concat([
        { name: 'ghcr-token', value: ghcrToken }
        { name: 'database-url', value: databaseUrl }
        { name: 'jwt-secret', value: jwtSecret }
      ], hasGemini ? [ { name: 'gemini-api-key', value: geminiApiKey } ] : [])
    }
    template: {
      containers: [
        {
          name: 'fitwise'
          image: image
          resources: { cpu: json('0.5'), memory: '1Gi' }
          env: concat([
            { name: 'DATABASE_URL', secretRef: 'database-url' }
            { name: 'JWT_SECRET', secretRef: 'jwt-secret' }
          ], hasGemini ? [ { name: 'GEMINI_API_KEY', secretRef: 'gemini-api-key' } ] : [])
        }
      ]
      // one replica at most: Socket.IO presence is kept in memory
      scale: { minReplicas: 0, maxReplicas: 1 }
    }
  }
}

output url string = 'https://${app.properties.configuration.ingress.fqdn}'
