# Only names the database releases in use; the build copies these images
# unchanged. Dependabot updates both lines.

# Stays within the version Overleaf's Toolkit uses (ci/mongo-image.sh)
FROM mongo:8.0.40@sha256:409c6c0c62512e19f2b24460e17d5114ed147d555ef4b782d72c902cb816c81c
# Takes the place of Redis: same protocol, but open source (BSD)
FROM valkey/valkey:9.2.2@sha256:4f4df4329a2987d49cc51196136f523cbba2f8bd331cca23a7d85ca058e2d28d
