# Laboratorio Automatizado: Kea DHCP (HA) + BIND9 (Maestro/Esclavo) con Vagrant

Este proyecto despliega de forma totalmente reproducible un laboratorio de red corporativa sobre **Debian 12 (Bookworm)** mediante **Vagrant** y **VirtualBox**, compuesto por 5 máquinas virtuales interconectadas en la red interna `red_asir` (`192.168.10.0/24`).

---

## Arquitectura del Laboratorio

```text
                       [ RED INTERNA VIRTUALBOX: red_asir (192.168.10.0/24) ]
                                                │
         ┌───────────────────┬──────────────────┼──────────────────┬──────────────────┐
         │                   │                  │                  │                  │
         ▼                   ▼                  ▼                  ▼                  ▼
    ┌──────────┐        ┌──────────┐       ┌──────────┐       ┌──────────┐       ┌──────────┐
    │   kea1   │        │   kea2   │       │   dns1   │       │   dns2   │       │ cliente  │
    │ 10.1/10.2│        │ 10.3     │       │ 10.10    │       │ 10.11    │       │ .100-.200│
    │ Kea HA-1 │◄──────►│ Kea HA-2 │       │ BIND9 M. │◄──────►│ BIND9 E. │       │  (DHCP)  │
    │ Kea DDNS │  HTTP  │ Standby  │       │ +DDNS    │ AXFR/  │ Esclavo  │       │          │
    │ GW + NAT │  :8001 │          │       │ Maestro  │ IXFR   │          │       │          │
    └──────────┘        └──────────┘       └──────────┘ TSIG   └──────────┘       └──────────┘
```

### Nodos Desplegados

| Máquina | IP(s) en `red_asir` (`eth1`) | Rol y Servicios |
| :--- | :--- | :--- |
| **`dns1`** | `192.168.10.10/24` | DNS Autoritativo Maestro (`bind9`) para `asir.lan` y `10.168.192.in-addr.arpa`, receptor DDNS |
| **`dns2`** | `192.168.10.11/24` | DNS Autoritativo Esclavo (`bind9`) con transferencias firmadas (`AXFR`/`IXFR` con `transfer-key`) |
| **`kea1`** | `192.168.10.1/24` (VIP)<br>`192.168.10.2/24` (HA) | Gateway/NAT (`nftables` + `ip_forward`), Kea DHCPv4 Primario (`hot-standby`), Kea DDNS (`ddns-key`) |
| **`kea2`** | `192.168.10.3/24` | Kea DHCPv4 Secundario (`hot-standby`, sincronización de leases y conmutación automática) |
| **`cliente`** | Dinámica (`192.168.10.100-200`) | Cliente Debian de pruebas con `dnsutils`, `isc-dhcp-client`, `iputils-ping` y `curl` |

---

## Contenido del Paquete

* `Vagrantfile`: Definición e infraestructura como código de las 5 VMs, redes y aprovisionamiento idempotente.
* `arrancar.sh`: Script de despliegue ordenado (`dns1`/`dns2` → `kea1`/`kea2` → `cliente` → verificación).
* `verificar.sh`: Script automatizado de pruebas (34 comprobaciones sobre VMs, servicios, red, DNS, TSIG, Kea HA, DDNS y conectividad).
* `configs/`: Configuraciones reales de servicio y claves TSIG (`kea1/`, `kea2/`, `dns1/`, `dns2/`).
* `INSTRUCCIONES.md`: Guía práctica de puesta en marcha, pruebas manuales y gestión diaria.
* `DOCUMENTACION.md`: Memoria técnica de arquitectura, decisiones de diseño y resolución de incidencias.
* `COMPROBACIONES.md`: **Informe con evidencias y capturas reales** de ejecución (`./verificar.sh`, DDNS, IXFR/AXFR y prueba de failover HA).

---

## Evidencia de Funcionamiento

![Verificación automática del laboratorio (34/34 PASS)](./capturas/01_verificar_sh.png)

Consulta todas las capturas y logs reales en [`COMPROBACIONES.md`](COMPROBACIONES.md).

---

## Requisitos Previos

* **VirtualBox** (6.1 o 7.x)
* **Vagrant** (`vagrant --version`)

---

## Inicio Rápido

Abre una terminal en esta carpeta y ejecuta el script de arranque completo:

```bash
chmod +x arrancar.sh verificar.sh
./arrancar.sh
```

Si prefieres hacerlo manualmente paso a paso:

```bash
# 1. Validar sintaxis
vagrant validate

# 2. Levantar en orden (DNS -> DHCP HA -> Cliente)
vagrant up dns1 dns2
vagrant up kea1 kea2
vagrant up cliente

# 3. Ejecutar batería completa de comprobaciones
./verificar.sh
```

Para apagar o destruir el laboratorio al terminar:

```bash
vagrant halt        # Apagar conservando estado
vagrant destroy -f  # Eliminar completamente las VMs
```
