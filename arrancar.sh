#!/usr/bin/env bash
# =============================================================================
# Script de arranque ordenado del laboratorio Kea DHCP (HA) + BIND9 (DNS)
# =============================================================================
set -e

if [ ! -f "Vagrantfile" ]; then
  echo "ERROR: Ejecuta este script desde el directorio del Vagrantfile."
  exit 1
fi

echo "=== [1/4] Levantando servidores DNS (dns1, dns2) ==="
vagrant up dns1 dns2

echo "=== [2/4] Levantando servidores Kea DHCP HA (kea1, kea2) ==="
vagrant up kea1 kea2

echo "=== [3/4] Levantando cliente de pruebas (cliente) ==="
vagrant up cliente

echo "=== [4/4] Ejecutando comprobaciones automáticas ==="
chmod +x verificar.sh
./verificar.sh
