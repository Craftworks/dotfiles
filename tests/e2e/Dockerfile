# A Linux server for checks that need real ssh (tests/e2e/server.sh).
FROM debian:12

RUN apt-get update \
  && DEBIAN_FRONTEND=noninteractive apt-get install -y --no-install-recommends \
    openssh-server git curl xz-utils ca-certificates less \
  && rm -rf /var/lib/apt/lists/* \
  && rm -f /etc/ssh/ssh_host_* \
  && mkdir -p /run/sshd /etc/ssh/hostkeys /etc/ssh/authorized_keys \
  && useradd --create-home --shell /bin/bash tester \
  && usermod -p '*' tester \
  && echo 'LANG=C.UTF-8' >/etc/default/locale

COPY sshd.conf /etc/ssh/sshd_config.d/e2e.conf
COPY entrypoint.sh /usr/local/sbin/e2e-entrypoint
EXPOSE 22
ENTRYPOINT ["/usr/local/sbin/e2e-entrypoint"]
