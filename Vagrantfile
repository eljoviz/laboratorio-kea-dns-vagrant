# -*- mode: ruby -*-
# vi: set ft=ruby :

# =============================================================================
# LABORATORIO: Kea DHCP (HA) + BIND9 (Maestro/Esclavo)
# Red interna: 192.168.10.0/24  |  Intnet VirtualBox: red_asir
#
# NOTA: Vagrant siempre añade una NIC NAT como primera interfaz (eth0 / altname enp0s3)
# para su gestión interna (SSH). No se puede eliminar.
# La segunda NIC (eth1 / altname enp0s8) es la de la red interna red_asir.
# Todo se configura de forma estática en /etc/network/interfaces para que
# persista entre reinicios sin depender de detección dinámica.
# =============================================================================

Vagrant.configure("2") do |config|
  config.vm.box = "debian/bookworm64"

  # =========================================================================
  # 1. KEA1 — DHCP Primario + DDNS + Gateway  (192.168.10.1 / .2)
  # =========================================================================
  config.vm.define "kea1" do |kea1|
    kea1.vm.hostname = "kea1"
    # auto_config: false -> lo configuramos nosotros en /etc/network/interfaces
    kea1.vm.network "private_network",
      auto_config: false,
      virtualbox__intnet: "red_asir"
    kea1.vm.synced_folder "configs/kea1", "/tmp/configs"

    kea1.vm.provider "virtualbox" do |vb|
      vb.name   = "laboratorio-kea1"
      vb.memory = "1024"
      vb.cpus   = 1
    end

    kea1.vm.provision "shell", inline: <<-SHELL
      set -e
      export DEBIAN_FRONTEND=noninteractive

      echo "=== [kea1] Configurando red (eth1) ==="
      # Escribimos la configuración de red de forma permanente
      cat > /etc/network/interfaces <<'EOF'
# Interfaz de loopback
auto lo
iface lo inet loopback

# NIC 1 — NAT de Vagrant (gestión interna, no tocar)
auto eth0
iface eth0 inet dhcp

# NIC 2 — red_asir
# IP .1 = VIP del gateway (keepalived / IP visible para los clientes)
# IP .2 = IP física del nodo (usada por Kea HA para comunicarse con kea2)
auto eth1
iface eth1 inet static
    address 192.168.10.2
    netmask 255.255.255.0
    up ip addr add 192.168.10.1/24 dev eth1 label eth1:vip || true
EOF

      # Aplicar sin reiniciar
      ip addr flush dev eth1 2>/dev/null || true
      ip addr add 192.168.10.2/24 dev eth1
      ip addr add 192.168.10.1/24 dev eth1 label eth1:vip 2>/dev/null || true
      ip link set eth1 up

      echo "=== [kea1] Habilitando ip_forward (NAT/routing) ==="
      echo "net.ipv4.ip_forward=1" > /etc/sysctl.d/99-ip-forward.conf
      sysctl -w net.ipv4.ip_forward=1

      echo "=== [kea1] Instalando paquetes ==="
      apt-get update -y
      apt-get install -y kea-dhcp4-server kea-dhcp-ddns-server kea-ctrl-agent nftables iproute2

      echo "=== [kea1] Copiando configuraciones ==="
      mkdir -p /etc/kea /run/kea /var/lib/kea
      cp /tmp/configs/kea-dhcp4.conf       /etc/kea/kea-dhcp4.conf
      cp /tmp/configs/kea-dhcp-ddns.conf   /etc/kea/kea-dhcp-ddns.conf
      cp /tmp/configs/kea-ctrl-agent.conf  /etc/kea/kea-ctrl-agent.conf
      cp /tmp/configs/nftables.conf        /etc/nftables.conf
      cp /tmp/configs/ddns.key             /etc/kea/ddns.key 2>/dev/null || true

      echo "=== [kea1] Corrigiendo nombre de interfaz en kea-dhcp4.conf y NAT en nftables.conf ==="
      sed -i 's/"enp0s8"/"eth1"/g' /etc/kea/kea-dhcp4.conf
      sed -i 's/oifname "enp0s3" snat to [0-9.]\+/oifname "eth0" masquerade/g' /etc/nftables.conf

      echo "=== [kea1] Ajustando permisos ==="
      chown -R _kea:_kea /etc/kea /var/lib/kea /run/kea

      echo "=== [kea1] Activando y arrancando servicios ==="
      systemctl enable nftables kea-dhcp-ddns-server kea-dhcp4-server
      systemctl restart nftables
      systemctl restart kea-dhcp-ddns-server
      systemctl restart kea-dhcp4-server

      echo ""
      echo ">>> [kea1] RED FINAL:"
      ip -4 addr show eth1
      echo ">>> [kea1] Aprovisionamiento completado. <<<"
    SHELL
  end

  # =========================================================================
  # 2. KEA2 — DHCP Secundario / Standby  (192.168.10.3)
  # =========================================================================
  config.vm.define "kea2" do |kea2|
    kea2.vm.hostname = "kea2"
    kea2.vm.network "private_network",
      auto_config: false,
      virtualbox__intnet: "red_asir"
    kea2.vm.synced_folder "configs/kea2", "/tmp/configs"

    kea2.vm.provider "virtualbox" do |vb|
      vb.name   = "laboratorio-kea2"
      vb.memory = "1024"
      vb.cpus   = 1
    end

    kea2.vm.provision "shell", inline: <<-SHELL
      set -e
      export DEBIAN_FRONTEND=noninteractive

      echo "=== [kea2] Configurando red (eth1) ==="
      cat > /etc/network/interfaces <<'EOF'
auto lo
iface lo inet loopback

auto eth0
iface eth0 inet dhcp

auto eth1
iface eth1 inet static
    address 192.168.10.3
    netmask 255.255.255.0
EOF

      ip addr flush dev eth1 2>/dev/null || true
      ip addr add 192.168.10.3/24 dev eth1
      ip link set eth1 up

      echo "=== [kea2] Instalando paquetes ==="
      apt-get update -y
      apt-get install -y kea-dhcp4-server kea-ctrl-agent nftables iproute2

      echo "=== [kea2] Copiando configuraciones ==="
      mkdir -p /etc/kea /run/kea /var/lib/kea
      cp /tmp/configs/kea-dhcp4.conf      /etc/kea/kea-dhcp4.conf
      cp /tmp/configs/kea-ctrl-agent.conf /etc/kea/kea-ctrl-agent.conf
      cp /tmp/configs/nftables.conf       /etc/nftables.conf
      cp /tmp/configs/ddns.key            /etc/kea/ddns.key 2>/dev/null || true

      echo "=== [kea2] Corrigiendo nombre de interfaz en kea-dhcp4.conf ==="
      sed -i 's/"enp0s8"/"eth1"/g' /etc/kea/kea-dhcp4.conf

      echo "=== [kea2] Ajustando permisos ==="
      chown -R _kea:_kea /etc/kea /var/lib/kea /run/kea

      echo "=== [kea2] Activando y arrancando servicios ==="
      systemctl enable nftables kea-dhcp4-server
      systemctl restart nftables
      systemctl restart kea-dhcp4-server

      echo ""
      echo ">>> [kea2] RED FINAL:"
      ip -4 addr show eth1
      echo ">>> [kea2] Aprovisionamiento completado. <<<"
    SHELL
  end

  # =========================================================================
  # 3. DNS1 — BIND9 Maestro  (192.168.10.10)
  # =========================================================================
  config.vm.define "dns1" do |dns1|
    dns1.vm.hostname = "dns1"
    dns1.vm.network "private_network",
      auto_config: false,
      virtualbox__intnet: "red_asir"
    dns1.vm.synced_folder "configs/dns1", "/tmp/configs"

    dns1.vm.provider "virtualbox" do |vb|
      vb.name   = "laboratorio-dns1"
      vb.memory = "1024"
      vb.cpus   = 1
    end

    dns1.vm.provision "shell", inline: <<-SHELL
      set -e
      export DEBIAN_FRONTEND=noninteractive

      echo "=== [dns1] Configurando red (eth1) ==="
      cat > /etc/network/interfaces <<'EOF'
auto lo
iface lo inet loopback

auto eth0
iface eth0 inet dhcp

auto eth1
iface eth1 inet static
    address 192.168.10.10
    netmask 255.255.255.0
EOF

      ip addr flush dev eth1 2>/dev/null || true
      ip addr add 192.168.10.10/24 dev eth1
      ip link set eth1 up

      echo "=== [dns1] Instalando paquetes ==="
      apt-get update -y
      apt-get install -y bind9 bind9utils dnsutils

      echo "=== [dns1] Copiando configuraciones y zonas ==="
      mkdir -p /etc/bind /var/lib/bind
      cp /tmp/configs/named.conf.local    /etc/bind/named.conf.local
      cp /tmp/configs/named.conf.options  /etc/bind/named.conf.options
      cp /tmp/configs/transfer.key        /etc/bind/transfer.key
      cp /tmp/configs/ddns.key            /etc/bind/ddns.key
      cp /tmp/configs/db.asir.lan         /var/lib/bind/db.asir.lan
      cp /tmp/configs/db.10.168.192       /var/lib/bind/db.10.168.192

      echo "=== [dns1] Ajustando permisos ==="
      chown root:bind /etc/bind/named.conf.local \
                      /etc/bind/named.conf.options \
                      /etc/bind/transfer.key \
                      /etc/bind/ddns.key
      chmod 640 /etc/bind/transfer.key /etc/bind/ddns.key
      chown bind:bind /var/lib/bind/db.asir.lan /var/lib/bind/db.10.168.192
      chmod 775 /var/lib/bind

      echo "=== [dns1] Activando y arrancando named ==="
      systemctl enable named
      systemctl restart named

      echo ""
      echo ">>> [dns1] RED FINAL:"
      ip -4 addr show eth1
      echo ">>> [dns1] Estado de named:"
      systemctl is-active named
      echo ">>> [dns1] Aprovisionamiento completado. <<<"
    SHELL
  end

  # =========================================================================
  # 4. DNS2 — BIND9 Esclavo  (192.168.10.11)
  # =========================================================================
  config.vm.define "dns2" do |dns2|
    dns2.vm.hostname = "dns2"
    dns2.vm.network "private_network",
      auto_config: false,
      virtualbox__intnet: "red_asir"
    dns2.vm.synced_folder "configs/dns2", "/tmp/configs"

    dns2.vm.provider "virtualbox" do |vb|
      vb.name   = "laboratorio-dns2"
      vb.memory = "1024"
      vb.cpus   = 1
    end

    dns2.vm.provision "shell", inline: <<-SHELL
      set -e
      export DEBIAN_FRONTEND=noninteractive

      echo "=== [dns2] Configurando red (eth1) ==="
      cat > /etc/network/interfaces <<'EOF'
auto lo
iface lo inet loopback

auto eth0
iface eth0 inet dhcp

auto eth1
iface eth1 inet static
    address 192.168.10.11
    netmask 255.255.255.0
EOF

      ip addr flush dev eth1 2>/dev/null || true
      ip addr add 192.168.10.11/24 dev eth1
      ip link set eth1 up

      echo "=== [dns2] Instalando paquetes ==="
      apt-get update -y
      apt-get install -y bind9 bind9utils dnsutils

      echo "=== [dns2] Copiando configuraciones y claves ==="
      mkdir -p /etc/bind /var/lib/bind /var/cache/bind
      cp /tmp/configs/named.conf.local    /etc/bind/named.conf.local
      cp /tmp/configs/named.conf.options  /etc/bind/named.conf.options
      cp /tmp/configs/transfer.key        /etc/bind/transfer.key

      echo "=== [dns2] Ajustando permisos ==="
      chown root:bind /etc/bind/named.conf.local \
                      /etc/bind/named.conf.options \
                      /etc/bind/transfer.key
      chmod 640 /etc/bind/transfer.key
      chown -R bind:bind /var/lib/bind /var/cache/bind
      chmod -R 775 /var/lib/bind /var/cache/bind

      echo "=== [dns2] Activando y arrancando named ==="
      systemctl enable named
      systemctl restart named

      echo ""
      echo ">>> [dns2] RED FINAL:"
      ip -4 addr show eth1
      echo ">>> [dns2] Estado de named:"
      systemctl is-active named
      echo ">>> [dns2] Aprovisionamiento completado. <<<"
    SHELL
  end

  # =========================================================================
  # 5. CLIENTE — DHCP desde Kea  (192.168.10.100-200)
  # =========================================================================
  config.vm.define "cliente" do |cliente|
    cliente.vm.hostname = "cliente"
    # auto_config: false para que Vagrant NO toque la segunda interfaz.
    # El DHCP de Kea le dará la IP al arrancar el sistema operativo.
    cliente.vm.network "private_network",
      auto_config: false,
      virtualbox__intnet: "red_asir"

    cliente.vm.provider "virtualbox" do |vb|
      vb.name   = "laboratorio-cliente"
      vb.memory = "512"
      vb.cpus   = 1
    end

    cliente.vm.provision "shell", inline: <<-SHELL
      # SIN set -e: el dhclient puede tardar o reintentar, no queremos abortar
      export DEBIAN_FRONTEND=noninteractive

      echo "=== [cliente] Instalando herramientas ==="
      apt-get update -y
      apt-get install -y dnsutils iputils-ping isc-dhcp-client net-tools curl

      echo "=== [cliente] Configurando eth1 para obtener IP de Kea DHCP ==="
      cat > /etc/network/interfaces <<'EOF'
auto lo
iface lo inet loopback

# NIC 1 — NAT de Vagrant (gestión interna, SSH)
auto eth0
iface eth0 inet dhcp

# NIC 2 — red_asir: pide IP al servidor Kea DHCP (pool 192.168.10.100-200)
auto eth1
iface eth1 inet dhcp
EOF

      echo "=== [cliente] Levantando eth1 y solicitando IP a Kea ==="
      ip link set eth1 up
      ip addr flush dev eth1 2>/dev/null || true

      # Intentar DHCP hasta 5 veces (por si Kea aún está arrancando)
      for i in 1 2 3 4 5; do
        echo "--- Intento $i/5 de dhclient ---"
        timeout 15 dhclient -1 -v eth1 && break
        echo "    Sin respuesta, esperando 10s..."
        sleep 10
      done

      echo ""
      echo ">>> [cliente] RED FINAL:"
      ip -4 addr show eth1
      echo ">>> [cliente] Tabla de rutas:"
      ip route show
      echo ">>> [cliente] DNS recibido por DHCP (resolv.conf):"
      cat /etc/resolv.conf
      echo ">>> [cliente] Aprovisionamiento completado. <<<"
    SHELL
  end

end
