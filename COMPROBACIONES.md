# Evidencias y Comprobaciones Reales del Laboratorio

Este documento recoge las **salidas reales de terminal** obtenidas al desplegar el laboratorio con Vagrant y ejecutar las pruebas de validación completas.

---

## 1. Ejecución del Script de Verificación Automática (`./verificar.sh`)

![Verificación automática del laboratorio (34/34 PASS)](./capturas/01_verificar_sh.png)

Resultado de ejecutar `./verificar.sh` sobre las 5 máquinas virtuales activas:

```text
======================================================================
 1. ESTADO DE LAS MÁQUINAS VIRTUALES (vagrant status)
======================================================================
  [PASS] VM 'dns1' está en ejecución (running)
  [PASS] VM 'dns2' está en ejecución (running)
  [PASS] VM 'kea1' está en ejecución (running)
  [PASS] VM 'kea2' está en ejecución (running)
  [PASS] VM 'cliente' está en ejecución (running)

======================================================================
 2. SERVICIOS SYSTEMD Y PARÁMETROS DEL SISTEMA
======================================================================
  [PASS] [dns1] Servicio 'named' activo
  [PASS] [dns2] Servicio 'named' activo
  [PASS] [kea1] Servicio 'kea-dhcp4-server' activo
  [PASS] [kea1] Servicio 'kea-dhcp-ddns-server' activo
  [PASS] [kea1] Servicio 'nftables' activo
  [PASS] [kea2] Servicio 'kea-dhcp4-server' activo
  [PASS] [kea2] Servicio 'nftables' activo
  [PASS] [kea1] net.ipv4.ip_forward = 1 (enrutamiento habilitado)

======================================================================
 3. DIRECCIONAMIENTO DE RED EN INTERFAZ INTERNA (eth1 / red_asir)
======================================================================
  [PASS] [kea1] eth1 tiene 192.168.10.1/24
  [PASS] [kea1] eth1 tiene 192.168.10.2/24
  [PASS] [kea2] eth1 tiene 192.168.10.3/24
  [PASS] [dns1] eth1 tiene 192.168.10.10/24
  [PASS] [dns2] eth1 tiene 192.168.10.11/24
  [PASS] [cliente] eth1 obtuvo IP válida del pool DHCP: 192.168.10.100

======================================================================
 4. VERIFICACIÓN DNS MAESTRO (dns1) Y ESCLAVO (dns2) + TSIG AXFR
======================================================================
  [PASS] [dns1] Zona asir.lan cargada (SOA serial: 2026102613)
  [PASS] [dns2] Zona asir.lan sincronizada con dns1 (SOA serial: 2026102613)
  [PASS] [dns2] Transferencia AXFR desde dns1 autenticada con transfer-key OK
  [PASS] [dns1] Resolución inversa 192.168.10.10 -> dns1.asir.lan.

======================================================================
 5. ALTA DISPONIBILIDAD KEA DHCP (HOT-STANDBY) Y SINCRONIZACIÓN LEASES
======================================================================
  [PASS] [kea1] Listener HA escuchando en 192.168.10.2:8001
  [PASS] [kea2] Listener HA escuchando en 192.168.10.3:8001
  [PASS] [kea1] Concesión 192.168.10.100 presente en /var/lib/kea/kea-leases4.csv
  [PASS] [kea2] Concesión 192.168.10.100 replicada en /var/lib/kea/kea-leases4.csv (HA sync OK)

======================================================================
 6. DDNS DINÁMICO Y CONECTIVIDAD DESDE EL CLIENTE
======================================================================
  [PASS] [DDNS -> dns1] cliente.asir.lan resuelve a 192.168.10.100
  [PASS] [DDNS -> dns2] cliente.asir.lan replicado en esclavo -> 192.168.10.100
  [PASS] [cliente] Ping a 192.168.10.1 OK
  [PASS] [cliente] Ping a 192.168.10.2 OK
  [PASS] [cliente] Ping a 192.168.10.3 OK
  [PASS] [cliente] Ping a 192.168.10.10 OK
  [PASS] [cliente] Ping a 192.168.10.11 OK

======================================================================
 RESUMEN FINAL DE COMPROBACIONES
======================================================================
  Pruebas superadas: 34
  Pruebas fallidas : 0

  RESULTADO: LABORATORIO 100% OPERATIVO
```

---

## 2. Concesión DHCP en el Cliente y Parámetros Recibidos

![Concesión DHCP y resolución DNS en el cliente](./capturas/02_cliente_dhcp_ddns.png)

Al solicitar IP en `eth1` (`red_asir`), el cliente recibe oferta y confirmación desde el nodo primario `kea1` (`192.168.10.2`):

```text
DHCPDISCOVER on eth1 to 255.255.255.255 port 67 interval 4
DHCPOFFER of 192.168.10.100 from 192.168.10.2
DHCPREQUEST for 192.168.10.100 on eth1 to 255.255.255.255 port 67
DHCPACK of 192.168.10.100 from 192.168.10.2
bound to 192.168.10.100 -- renewal in 1531 seconds.

>>> [cliente] RED FINAL:
3: eth1: <BROADCAST,MULTICAST,UP,LOWER_UP> mtu 1500 qdisc fq_codel state UP group default qlen 1000
    altname enp0s8
    inet 192.168.10.100/24 brd 192.168.10.255 scope global dynamic eth1
       valid_lft 3600sec preferred_lft 3600sec

>>> [cliente] DNS recibido por DHCP (resolv.conf):
domain asir.lan
search asir.lan
nameserver 192.168.10.10
nameserver 192.168.10.11
```

Registro en `/var/lib/kea/kea-leases4.csv` (con `fqdn_fwd=1` y `fqdn_rev=1`):

```csv
address,hwaddr,client_id,valid_lifetime,expire,subnet_id,fqdn_fwd,fqdn_rev,hostname,state,user_context
192.168.10.100,08:00:27:99:e6:2c,,3600,1797257963,1,1,1,cliente.asir.lan,0,
```

---

## 3. Actualización Dinámica DDNS (TSIG `ddns-key`) y Replicación IXFR (`transfer-key`)

![Actualización dinámica DDNS e IXFR TSIG en dns1](./capturas/03_dns_ddns_ixfr.png)

Logs reales en `dns1` (`journalctl -u named`) al producirse la concesión DHCP en `cliente`:

```text
dns1 named[2172]: zone asir.lan/IN: sending notifies (serial 2026102613)
dns1 named[2172]: client 192.168.10.2#55791/key ddns-key: updating zone '10.168.192.in-addr.arpa/IN': deleting rrset at '100.10.168.192.in-addr.arpa' PTR
dns1 named[2172]: client 192.168.10.2#55791/key ddns-key: updating zone '10.168.192.in-addr.arpa/IN': adding an RR at '100.10.168.192.in-addr.arpa' PTR cliente.asir.lan.
dns1 named[2172]: client 192.168.10.2#55791/key ddns-key: updating zone '10.168.192.in-addr.arpa/IN': adding an RR at '100.10.168.192.in-addr.arpa' DHCID AAABXdlvS69sw74xEjZZb/ulJVNQ0/kGjnja5kxRsSA3zh0=
dns1 named[2172]: zone 10.168.192.in-addr.arpa/IN: sending notifies (serial 2026102610)
dns1 named[2172]: client 192.168.10.11#39195/key transfer-key (asir.lan): transfer of 'asir.lan/IN': IXFR started: TSIG transfer-key (serial 2026102612 -> 2026102613)
dns1 named[2172]: client 192.168.10.11#39195/key transfer-key (asir.lan): transfer of 'asir.lan/IN': IXFR ended: 1 messages, 6 records, 337 bytes, 0.001 secs (serial 2026102613)
dns1 named[2172]: client 192.168.10.11#36983/key transfer-key (10.168.192.in-addr.arpa): transfer of '10.168.192.in-addr.arpa/IN': IXFR started: TSIG transfer-key (serial 2026102609 -> 2026102610)
dns1 named[2172]: client 192.168.10.11#36983/key transfer-key (10.168.192.in-addr.arpa): transfer of '10.168.192.in-addr.arpa/IN': IXFR ended: 1 messages, 8 records, 433 bytes, 0.001 secs (serial 2026102610)
```

---

## 4. Prueba Real de Alta Disponibilidad (Failover `kea1` → `kea2`)

![Prueba real de failover HA entre kea1 y kea2](./capturas/04_kea_ha_failover.png)

Se detuvo `kea-dhcp4-server` en `kea1` para comprobar la conmutación automática hacia `kea2` y la posterior recuperación:

```text
=== 1. Deteniendo kea-dhcp4-server en kea1 ===
=== 2. Esperando 35s (max-response-delay=30s) para que kea2 detecte caída ===
kea2 kea-dhcp4[3092]: INFO  HA_STATE_TRANSITION server transitions from HOT-STANDBY to PARTNER-DOWN state, partner state is UNDEFINED
kea2 kea-dhcp4[3092]: INFO  HA_LEASE_UPDATES_DISABLED lease updates will not be sent to the partner while in PARTNER-DOWN state

=== 3. Renovando DHCP en cliente (responde 192.168.10.3 / kea2) ===
DHCPDISCOVER on eth1 to 255.255.255.255 port 67 interval 7
DHCPOFFER of 192.168.10.100 from 192.168.10.3
DHCPREQUEST for 192.168.10.100 on eth1 to 255.255.255.255 port 67
DHCPACK of 192.168.10.100 from 192.168.10.3
bound to 192.168.10.100 -- renewal in 1521 seconds.

=== 4. Restaurando kea1 ===
kea1 kea-dhcp4[3698]: INFO  HA_STATE_TRANSITION server transitions from WAITING to SYNCING state, partner state is PARTNER-DOWN
kea1 kea-dhcp4[3698]: INFO  HA_SYNC_START starting lease database synchronization with kea2
kea1 kea-dhcp4[3698]: INFO  HA_SYNC_SUCCESSFUL lease database synchronization with kea2 completed successfully in 1.917 ms
kea1 kea-dhcp4[3698]: INFO  HA_STATE_TRANSITION server transitions from SYNCING to READY state, partner state is PARTNER-DOWN
```
