# Guía de Uso y Pruebas: Laboratorio Kea DHCP (HA) + BIND9 (DNS)

Esta guía explica cómo desplegar el laboratorio desde cero, cómo ejecutar la batería automática de comprobaciones y cómo realizar manualmente cada verificación funcional (incluyendo la prueba de caída o *failover*).

---

## 1. Despliegue del Laboratorio

Sitúate en la carpeta donde se encuentra el `Vagrantfile`:

```bash
cd /ruta/a/la/carpeta/vagrant
```

### Opción A: Arranque automático con verificación (Recomendado)

```bash
chmod +x arrancar.sh verificar.sh
./arrancar.sh
```

Este script levanta primero los servidores DNS, después el clúster Kea HA, luego el cliente y finaliza ejecutando `./verificar.sh`.

### Opción B: Arranque manual por fases

```bash
# 1. Servidores DNS (Maestro y Esclavo)
vagrant up dns1 dns2

# 2. Servidores DHCP en Alta Disponibilidad (Hot-Standby)
vagrant up kea1 kea2

# 3. Cliente de pruebas (solicitará IP por DHCP a Kea)
vagrant up cliente
```

> **Nota sobre las interfaces de red:** Vagrant crea obligatoriamente una primera interfaz `eth0` (alias `enp0s3`) en modo NAT para poder gestionar las VMs por SSH (`vagrant ssh`). La segunda interfaz `eth1` (alias `enp0s8`) corresponde a la red interna aislada `red_asir` (`192.168.10.0/24`), donde operan todos los servicios del laboratorio.

---

## 2. Verificación Automática (`./verificar.sh`)

Para comprobar en cualquier momento que los 5 nodos y todos sus servicios funcionan correctamente:

```bash
./verificar.sh
```

El script ejecuta **34 comprobaciones** agrupadas en 6 bloques:
1. **Estado de las VMs** (`running` en `dns1`, `dns2`, `kea1`, `kea2`, `cliente`).
2. **Servicios systemd y kernel** (`named`, `kea-dhcp4-server`, `kea-dhcp-ddns-server`, `nftables`, `net.ipv4.ip_forward = 1`).
3. **Direccionamiento IPv4 en `eth1`** (incluyendo la VIP `192.168.10.1` en `kea1` y la IP dinámica `192.168.10.100-200` en `cliente`).
4. **DNS Maestro/Esclavo y TSIG** (coincidencia de número de serie SOA entre `dns1` y `dns2`, transferencia `AXFR` con `transfer.key` y resolución inversa `PTR`).
5. **Kea HA** (listeners HTTP en `:8001` en `192.168.10.2` y `192.168.10.3`, y replicación del lease en `/var/lib/kea/kea-leases4.csv` en ambos nodos).
6. **DDNS y Conectividad** (resolución de `cliente.asir.lan` en `dns1` y `dns2` y `ping` desde `cliente` a los 5 extremos).

---

## 3. Comprobaciones Manuales Detalladas

### A. Servidor DNS Maestro (`dns1`) y Esclavo (`dns2`)

```bash
# Comprobar que el número de serie SOA coincide entre maestro y esclavo
vagrant ssh dns1 -c "dig @127.0.0.1 asir.lan SOA +short"
vagrant ssh dns2 -c "dig @127.0.0.1 asir.lan SOA +short"

# Probar transferencia de zona AXFR autenticada con clave TSIG desde dns2
vagrant ssh dns2 -c "sudo dig @192.168.10.10 asir.lan AXFR -k /etc/bind/transfer.key"

# Probar resolución directa e inversa
vagrant ssh dns1 -c "dig @127.0.0.1 router.asir.lan +short"
vagrant ssh dns1 -c "dig @127.0.0.1 -x 192.168.10.10 +short"
```

### B. Clúster Kea DHCP en Alta Disponibilidad (`kea1` y `kea2`)

```bash
# Verificar puertos de sincronización HA (:8001) y agente de control (:8000)
vagrant ssh kea1 -c "sudo ss -tlnp | grep -E '8000|8001'"
vagrant ssh kea2 -c "sudo ss -tlnp | grep -E '8000|8001'"

# Ver tabla de concesiones sincronizada en ambos nodos
vagrant ssh kea1 -c "cat /var/lib/kea/kea-leases4.csv"
vagrant ssh kea2 -c "cat /var/lib/kea/kea-leases4.csv"
```

### C. Actualización Dinámica (DDNS) y Red en el Cliente (`cliente`)

```bash
# Ver IP asignada en la red interna, rutas y servidores DNS recibidos por DHCP
vagrant ssh cliente -c "ip -4 addr show eth1"
vagrant ssh cliente -c "ip route show"
vagrant ssh cliente -c "cat /etc/resolv.conf"

# Comprobar que el cliente se ha registrado dinámicamente en dns1 y replicado en dns2
vagrant ssh cliente -c "dig @192.168.10.10 cliente.asir.lan +short"
vagrant ssh cliente -c "dig @192.168.10.11 cliente.asir.lan +short"
vagrant ssh cliente -c "dig @192.168.10.10 -x 192.168.10.100 +short"
```

### D. Prueba de Tolerancia a Fallos (Failover HA `kea1` -> `kea2`)

Para demostrar que `kea2` asume el servicio DHCP si `kea1` cae:

```bash
# 1. Detener el servicio DHCP en el nodo primario (kea1)
vagrant ssh kea1 -c "sudo systemctl stop kea-dhcp4-server"

# 2. Esperar ~35 segundos (max-response-delay = 30000 ms) y revisar logs de kea2
sleep 35
vagrant ssh kea2 -c "sudo journalctl -u kea-dhcp4-server -n 10 --no-pager"
# Debe aparecer: server transitions from HOT-STANDBY to PARTNER-DOWN state

# 3. Liberar y renovar IP en el cliente: ahora responderá 192.168.10.3 (kea2)
vagrant ssh cliente -c "sudo dhclient -r eth1 && sudo dhclient -1 -v eth1"

# 4. Volver a arrancar kea1 y comprobar la resincronización automática
vagrant ssh kea1 -c "sudo systemctl start kea-dhcp4-server"
sleep 10
vagrant ssh kea1 -c "sudo journalctl -u kea-dhcp4-server -n 15 --no-pager"
# Debe aparecer: HA_SYNC_SUCCESSFUL lease database synchronization with kea2 completed
```

---

## 4. Comandos de Gestión y Solución de Problemas

| Acción | Comando |
| :--- | :--- |
| Ver estado de las 5 VMs | `vagrant status` |
| Entrar por SSH a una VM | `vagrant ssh <maquina>` |
| Re-aplicar aprovisionamiento | `vagrant provision <maquina>` |
| Apagar el laboratorio | `vagrant halt` |
| Reanudar tras apagado | `vagrant up` |
| Destruir todas las VMs | `vagrant destroy -f` |

* **Si el cliente no recibe IP al hacer `vagrant up` todo de golpe**: asegúrate de que `kea1` y `kea2` han terminado de arrancar o ejecuta en el cliente `vagrant ssh cliente -c "sudo dhclient -r eth1 && sudo dhclient -1 -v eth1"`.
* **Para ver los resultados reales obtenidos en este laboratorio**, consulta [`COMPROBACIONES.md`](COMPROBACIONES.md).
