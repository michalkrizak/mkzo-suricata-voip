# Útočný kontejner – nástroje pro skenování, enumeraci a zátěž SIP
FROM python:3.12-slim

ENV DEBIAN_FRONTEND=noninteractive
RUN apt-get update \
 && apt-get install -y --no-install-recommends nmap sip-tester hping3 tcpdump iproute2 iputils-ping procps \
 && rm -rf /var/lib/apt/lists/*

RUN pip install --no-cache-dir sipvicious

WORKDIR /attacks
CMD ["bash"]
