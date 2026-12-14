#!/usr/bin/env bash
# =============================================================================
# Script de verificación automática del laboratorio Kea DHCP (HA) + BIND9 (DNS)
# Ejecutar desde la carpeta del proyecto (donde está el Vagrantfile).
# =============================================================================

set -u

PASS=0
FAIL=0

ok() {
  echo "  [PASS] $1"
  PASS=$((PASS + 1))
}

err() {
  echo "  [FAIL] $1"
  FAIL=$((FAIL + 1))
}

info() {
  echo "  [INFO] $1"
}

section() {
  echo ""
  echo "======================================================================"
  echo " $1"
  echo "======================================================================"
}

if [ ! -f "Vagrantfile" ]; then
  echo "ERROR: Ejecuta este script desde el directorio que contiene el Vagrantfile."
  exit 1
fi

# -----------------------------------------------------------------------------
section "1. ESTADO DE LAS MÁQUINAS VIRTUALES (vagrant status)"
# -----------------------------------------------------------------------------
STATUS_OUT=$(vagrant status --machine-readable 2>/dev/null)
for vm in dns1 dns2 kea1 kea2 cliente; do
  if echo "$STATUS_OUT" | grep -q "^[0-9]*,$vm,state,running$"; then
    ok "VM '$vm' está en ejecución (running)"
  else
    err "VM '$vm' NO está en ejecución"
  fi
done

# -----------------------------------------------------------------------------
section "2. SERVICIOS SYSTEMD Y PARÁMETROS DEL SISTEMA"
# -----------------------------------------------------------------------------
check_service() {
  local vm="$1"
  local svc="$2"
  if vagrant ssh "$vm" -c "systemctl is-active --quiet $svc" 2>/dev/null; then
    ok "[$vm] Servicio '$svc' activo"
  else
    err "[$vm] Servicio '$svc' INACTIVO"
  fi
}

check_service dns1 named
check_service dns2 named
check_service kea1 kea-dhcp4-server
check_service kea1 kea-dhcp-ddns-server
check_service kea1 nftables
check_service kea2 kea-dhcp4-server
check_service kea2 nftables

IP_FWD=$(vagrant ssh kea1 -c "cat /proc/sys/net/ipv4/ip_forward" 2>/dev/null | tr -d '\r\n')
if [ "$IP_FWD" = "1" ]; then
  ok "[kea1] net.ipv4.ip_forward = 1 (enrutamiento habilitado)"
else
  err "[kea1] net.ipv4.ip_forward = '$IP_FWD' (se esperaba 1)"
fi

# -----------------------------------------------------------------------------
section "3. DIRECCIONAMIENTO DE RED EN INTERFAZ INTERNA (eth1 / red_asir)"
# -----------------------------------------------------------------------------
check_ip() {
  local vm="$1"
  local expected="$2"
  local ips
  ips=$(vagrant ssh "$vm" -c "ip -4 -o addr show eth1 | awk '{print \$4}'" 2>/dev/null | tr -d '\r')
  if echo "$ips" | grep -q "^${expected}/24$"; then
    ok "[$vm] eth1 tiene ${expected}/24"
  else
    err "[$vm] eth1 NO tiene ${expected}/24 (actual: $(echo "$ips" | tr '\n' ' '))"
  fi
}

check_ip kea1 192.168.10.1
check_ip kea1 192.168.10.2
check_ip kea2 192.168.10.3
check_ip dns1 192.168.10.10
check_ip dns2 192.168.10.11

CLIENTE_IP=$(vagrant ssh cliente -c "ip -4 -o addr show eth1 | awk '{print \$4}' | cut -d/ -f1 | head -n1" 2>/dev/null | tr -d '\r\n')
if [[ "$CLIENTE_IP" =~ ^192\.168\.10\.(1[0-9]{2}|200)$ ]]; then
  ok "[cliente] eth1 obtuvo IP válida del pool DHCP: $CLIENTE_IP"
else
  err "[cliente] eth1 no tiene IP del pool 192.168.10.100-200 (actual: '$CLIENTE_IP')"
fi

# -----------------------------------------------------------------------------
section "4. VERIFICACIÓN DNS MAESTRO (dns1) Y ESCLAVO (dns2) + TSIG AXFR"
# -----------------------------------------------------------------------------
SOA_DNS1=$(vagrant ssh dns1 -c "dig @127.0.0.1 asir.lan SOA +short" 2>/dev/null | tr -d '\r\n')
SOA_DNS2=$(vagrant ssh dns2 -c "dig @127.0.0.1 asir.lan SOA +short" 2>/dev/null | tr -d '\r\n')

SERIAL1=$(echo "$SOA_DNS1" | awk '{print $3}')
SERIAL2=$(echo "$SOA_DNS2" | awk '{print $3}')

if [ -n "$SERIAL1" ]; then
  ok "[dns1] Zona asir.lan cargada (SOA serial: $SERIAL1)"
else
  err "[dns1] No responde SOA para asir.lan"
fi

if [ -n "$SERIAL2" ] && [ "$SERIAL1" = "$SERIAL2" ]; then
  ok "[dns2] Zona asir.lan sincronizada con dns1 (SOA serial: $SERIAL2)"
else
  err "[dns2] Zona asir.lan desincronizada o sin respuesta (dns1=$SERIAL1, dns2=$SERIAL2)"
fi

AXFR_OUT=$(vagrant ssh dns2 -c "sudo dig @192.168.10.10 asir.lan AXFR -k /etc/bind/transfer.key +noall +answer" 2>/dev/null | tr -d '\r')
if echo "$AXFR_OUT" | grep -q "SOA"; then
  ok "[dns2] Transferencia AXFR desde dns1 autenticada con transfer-key OK"
else
  err "[dns2] Falló la transferencia AXFR con clave TSIG"
fi

PTR_DNS1=$(vagrant ssh dns1 -c "dig @127.0.0.1 -x 192.168.10.10 +short" 2>/dev/null | tr -d '\r\n')
if [ -n "$PTR_DNS1" ]; then
  ok "[dns1] Resolución inversa 192.168.10.10 -> $PTR_DNS1"
else
  err "[dns1] Falló resolución inversa para 192.168.10.10"
fi

# -----------------------------------------------------------------------------
section "5. ALTA DISPONIBILIDAD KEA DHCP (HOT-STANDBY) Y SINCRONIZACIÓN LEASES"
# -----------------------------------------------------------------------------
if vagrant ssh kea1 -c "ss -tln | grep -q '192.168.10.2:8001'" 2>/dev/null; then
  ok "[kea1] Listener HA escuchando en 192.168.10.2:8001"
else
  err "[kea1] Listener HA NO escucha en 192.168.10.2:8001"
fi

if vagrant ssh kea2 -c "ss -tln | grep -q '192.168.10.3:8001'" 2>/dev/null; then
  ok "[kea2] Listener HA escuchando en 192.168.10.3:8001"
else
  err "[kea2] Listener HA NO escucha en 192.168.10.3:8001"
fi

# Comprobar estado HA desde logs recientes de Kea
HA_LOG1=$(vagrant ssh kea1 -c "sudo journalctl -u kea-dhcp4-server -n 40 --no-pager | grep -E 'HA_STATE|HOT_STANDBY|HA_SYNC' | tail -n 3" 2>/dev/null | tr -d '\r')
if [ -n "$HA_LOG1" ]; then
  ok "[kea1] Estado HA registrado en logs:"
  echo "$HA_LOG1" | sed 's/^/         /'
else
  info "[kea1] No hay mensajes recientes HA_STATE en los últimos 40 logs"
fi

if [ -n "$CLIENTE_IP" ]; then
  if vagrant ssh kea1 -c "grep -q '$CLIENTE_IP' /var/lib/kea/kea-leases4.csv" 2>/dev/null; then
    ok "[kea1] Concesión $CLIENTE_IP presente en /var/lib/kea/kea-leases4.csv"
  else
    err "[kea1] Concesión $CLIENTE_IP NO encontrada en kea-leases4.csv"
  fi

  if vagrant ssh kea2 -c "grep -q '$CLIENTE_IP' /var/lib/kea/kea-leases4.csv" 2>/dev/null; then
    ok "[kea2] Concesión $CLIENTE_IP replicada en /var/lib/kea/kea-leases4.csv (HA sync OK)"
  else
    err "[kea2] Concesión $CLIENTE_IP NO replicada en kea2"
  fi
fi

# -----------------------------------------------------------------------------
section "6. DDNS DINÁMICO Y CONECTIVIDAD DESDE EL CLIENTE"
# -----------------------------------------------------------------------------
DDNS_DNS1=$(vagrant ssh cliente -c "dig @192.168.10.10 cliente.asir.lan A +short" 2>/dev/null | tr -d '\r\n')
DDNS_DNS2=$(vagrant ssh cliente -c "dig @192.168.10.11 cliente.asir.lan A +short" 2>/dev/null | tr -d '\r\n')

if [ -n "$CLIENTE_IP" ] && [ "$DDNS_DNS1" = "$CLIENTE_IP" ]; then
  ok "[DDNS -> dns1] cliente.asir.lan resuelve a $DDNS_DNS1"
else
  err "[DDNS -> dns1] cliente.asir.lan devuelve '$DDNS_DNS1' (esperado: '$CLIENTE_IP')"
fi

if [ -n "$CLIENTE_IP" ] && [ "$DDNS_DNS2" = "$CLIENTE_IP" ]; then
  ok "[DDNS -> dns2] cliente.asir.lan replicado en esclavo -> $DDNS_DNS2"
else
  err "[DDNS -> dns2] cliente.asir.lan devuelve '$DDNS_DNS2' en esclavo (esperado: '$CLIENTE_IP')"
fi

for target in 192.168.10.1 192.168.10.2 192.168.10.3 192.168.10.10 192.168.10.11; do
  if vagrant ssh cliente -c "ping -c 1 -W 2 $target >/dev/null 2>&1" 2>/dev/null; then
    ok "[cliente] Ping a $target OK"
  else
    err "[cliente] Sin respuesta de ping a $target"
  fi
done

# -----------------------------------------------------------------------------
section "RESUMEN FINAL DE COMPROBACIONES"
# -----------------------------------------------------------------------------
echo "  Pruebas superadas: $PASS"
echo "  Pruebas fallidas : $FAIL"
echo ""

if [ "$FAIL" -eq 0 ]; then
  echo "  RESULTADO: LABORATORIO 100% OPERATIVO"
  exit 0
else
  echo "  RESULTADO: SE DETECTARON $FAIL FALLO(S)"
  exit 1
fi
