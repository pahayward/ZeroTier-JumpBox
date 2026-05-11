FROM ubuntu:22.04

ENV DEBIAN_FRONTEND=noninteractive
ENV ZT_NETWORK=<your_zerotier_network_id>

RUN apt-get update && \
    apt-get install -y ssh curl && \
    curl -s https://install.zerotier.com | bash && \
    mkdir -p /run/sshd /dev/net && \
    mknod /dev/net/tun c 10 200 || true

RUN echo 'PermitRootLogin yes' >> /etc/ssh/sshd_config

EXPOSE 22

CMD ["/bin/bash"]