# Asterisk – cíl útoků (Ubuntu 22.04 má Asterisk 18 v repozitáři universe)
FROM ubuntu:22.04

ENV DEBIAN_FRONTEND=noninteractive
RUN apt-get update \
 && apt-get install -y --no-install-recommends asterisk iptables iproute2 tcpdump \
 && rm -rf /var/lib/apt/lists/*

# Vlastní konfigurace se načítá přes #include ze složky custom
RUN echo '#include custom/pjsip.conf' >> /etc/asterisk/pjsip.conf \
 && echo '#include custom/extensions.conf' >> /etc/asterisk/extensions.conf

EXPOSE 5060/udp 5060/tcp 10000-10100/udp
CMD ["asterisk", "-f", "-vvv"]
