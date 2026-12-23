# What tests/e2e/linux.sh runs the checks in: the release of the CI runner
# (.github/workflows/check.yml), with the tools scripts/check needs. tmux and
# bash-completion are here because the runner has them, and tests must pass with
# them installed.
FROM ubuntu:24.04@sha256:541f4bc68ba6724c7bbf055e3f8e9fd1be134f690a5521a22e7904249ed82f09

RUN apt-get update \
  && DEBIAN_FRONTEND=noninteractive apt-get install -y --no-install-recommends \
    bash-completion bats ca-certificates curl git parallel shellcheck tmux xz-utils zsh \
  && rm -rf /var/lib/apt/lists/* \
  && useradd --create-home --shell /bin/bash tester

ENV LANG=C.UTF-8
USER tester
WORKDIR /home/tester
