using './main.bicep'

param image = 'ghcr.io/roibub/fitwise:c6c37daa'
param ghcrToken = readEnvironmentVariable('GHCR_TOKEN')
param databaseUrl = readEnvironmentVariable('DATABASE_URL')
param jwtSecret = readEnvironmentVariable('JWT_SECRET')
param geminiApiKey = readEnvironmentVariable('GEMINI_API_KEY', '')
