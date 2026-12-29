#!/bin/bash
set -e

STATE=$1
PRIORITY=$2
VIP=$3
IP1=$4
IP2=$5
IP3=$6

IFACE=$(ip route | grep default | awk '{print $5}' | head -n1)

sudo apt-get update
sudo apt-get install -y keepalived haproxy

echo "net.ipv4.ip_nonlocal_bind = 1" | sudo tee /etc/sysctl.d/99-nonlocal-bind.conf
sudo sysctl --system

cat <<EOT | sudo tee /etc/keepalived/check_apiserver.sh
#!/bin/sh
errorExit() {
    echo "*** \$*" 1>&2
    exit 1
}
nc -z -w 2 localhost 8443 || errorExit "HAProxy port 8443 is down"
EOT
sudo chmod +x /etc/keepalived/check_apiserver.sh

cat <<EOT | sudo tee /etc/keepalived/keepalived.conf
vrrp_script check_apiserver {
  script "/etc/keepalived/check_apiserver.sh"
  interval 3
  weight -2
  fall 10
  rise 2
}

vrrp_instance VI_1 {
    state ${STATE}
    interface ${IFACE}
    virtual_router_id 51
    priority ${PRIORITY}
    authentication {
        auth_type PASS
        auth_pass k8s_ha_secret
    }
    virtual_ipaddress {
        ${VIP}
    }
    track_script {
        check_apiserver
    }
}
EOT

cat <<EOT | sudo tee /etc/haproxy/haproxy.cfg
global
    log /dev/log local0
    maxconn 2000
    daemon

defaults
    log     global
    mode    tcp
    option  tcplog
    option  dontlognull
    timeout connect 5000ms
    timeout client  50000ms
    timeout server  50000ms

frontend k8s-api
    bind *:8443
    mode tcp
    default_backend k8s-masters

backend k8s-masters
    mode tcp
    option tcp-check
    balance roundrobin
    server ha-master-1 ${IP1}:6443 check fall 3 rise 2
    server ha-master-2 ${IP2}:6443 check fall 3 rise 2
    server ha-master-3 ${IP3}:6443 check fall 3 rise 2
EOT

sudo systemctl enable keepalived haproxy
sudo systemctl restart keepalived haproxy
