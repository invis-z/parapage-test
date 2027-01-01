# Only names the database releases in use; the build copies these images
# unchanged. Dependabot updates both lines.

# Stays within the version Overleaf's Toolkit uses (ci/mongo-image.sh)
FROM mongo:8.0.38@sha256:9441accde1ef1963cd2c03f8b375d0e68fd0eec1ee087fb5735a4a688023e4f4
# Takes the place of Redis: same protocol, but open source (BSD)
FROM valkey/valkey:9.2.1@sha256:1b0f8bddc9e92cfb06880738844dcfab84133c7b6a4825f5379cfcd7b8d53c70
