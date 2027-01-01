# Official Overleaf release + patches/, rebuilt the way Overleaf builds its own
# hotfix releases.
# Dependabot updates this line; the build reads the version from it.
FROM sharelatex/sharelatex:6.4.2

COPY patches/LICENSE /overleaf/LICENSE
COPY patches/*.patch /tmp/patches/
RUN for p in /tmp/patches/*.patch; do \
      echo "Applying $p" && git apply --whitespace=nowarn "$p" || exit 1; \
    done && rm -r /tmp/patches

RUN --mount=type=cache,target=/root/.cache \
    --mount=type=cache,target=/root/.yarn/berry/cache \
    --mount=type=cache,target=/overleaf/services/web/.cache \
    --mount=type=tmpfs,target=/tmp \
    node genScript compile | bash
