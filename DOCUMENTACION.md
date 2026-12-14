# Documentación Técnica: Laboratorio Kea DHCP (HA) y BIND9 (Maestro/Esclavo)

**Autor:** 2º ASIR — Administración de Servicios en Red  
**Entorno:** VirtualBox + Vagrant (`debian/bookworm64`)  
**Red interna:** `red_asir` (`192.168.10.0/24`)  

---

## 1. Resumen Ejecutivo y Objetivos

El objetivo de este proyecto es automatizar mediante **Infraestructura como Código (Vagrant)** un entorno completo de servicios de red esenciales en Linux:
1. **Servicio DHCPv4 en Alta Disponibilidad (`hot-standby`)** con **ISC Kea 2.2.0** (`kea1` y `kea2`), incluyendo sincronización de concesiones en tiempo real y conmutación automática ante fallos (*failover*).
2. **Actualización Dinámica de DNS (DDNS)** mediante el demonio `kea-dhcp-ddns`, autenticada con clave simétrica **TSIG (`HMAC-SHA256`)** hacia el servidor DNS maestro.
3. **Servicio DNS Autoritativo Maestro/Esclavo (`BIND9`)** (`dns1` y `dns2`) para la zona directa `asir.lan` y la zona inversa `10.168.192.in-addr.arpa`, con transferencias de zona (`AXFR`/`IXFR`) aseguradas mediante **TSIG**.
4. **Enrutamiento y Cortafuegos (`nftables`)** en `kea1` con `ip_forward=1` y traducción de direcciones (*masquerading*).
5. **Verificación automatizada** mediante el script [`verificar.sh`](verificar.sh) y documentación de evidencias reales en [`COMPROBACIONES.md`](COMPROBACIONES.md).

---

## 2. Topología y Flujo de Comunicaciones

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

### Ciclo completo de una concesión (DORA + HA + DDNS + IXFR)

1. **`cliente`** envía un `DHCPDISCOVER` por la interfaz interna `eth1`.
2. **`kea1`** (nodo `primary` en modo `hot-standby`) responde con `DHCPOFFER` / `DHCPACK` asignando una IP del pool `192.168.10.100 - 192.168.10.200`, la puerta de enlace `192.168.10.1`, el dominio `asir.lan` y los DNS `192.168.10.10, 192.168.10.11`.
3. **`kea1`** replica inmediatamente el *lease* a **`kea2`** (`192.168.10.3:8001`) a través del canal HTTP dedicado de la librería `libdhcp_ha.so`.
4. **`kea1`** envía una *NameChangeRequest* (NCR) por UDP al puerto local `127.0.0.1:53001` donde escucha `kea-dhcp-ddns`.
5. **`kea-dhcp-ddns`** firma una actualización dinámica (`DNS UPDATE`) con la clave TSIG **`ddns-key`** y la envía a **`dns1`** (`192.168.10.10:53`), creando el registro `A` (`cliente.asir.lan.`), el registro inverso `PTR` (`100.10.168.192.in-addr.arpa.`) y los registros `DHCID`.
6. **`dns1`** incrementa el número de serie SOA, envía un mensaje `NOTIFY` a **`dns2`** (`192.168.10.11`), y `dns2` solicita la transferencia incremental **`IXFR`** autenticada con la clave TSIG **`transfer-key`**.

---

## 3. Inventario de Nodos y Ficheros de Configuración

| Nodo | Hostname | IP(s) en `eth1` | Servicios | Ficheros clave (`configs/`) |
| :--- | :--- | :--- | :--- | :--- |
| **kea1** | `kea1` | `192.168.10.1/24` (VIP)<br>`192.168.10.2/24` (HA) | `kea-dhcp4-server`, `kea-dhcp-ddns-server`, `kea-ctrl-agent`, `nftables` | `kea-dhcp4.conf`, `kea-dhcp-ddns.conf`, `kea-ctrl-agent.conf`, `ddns.key`, `nftables.conf` |
| **kea2** | `kea2` | `192.168.10.3/24` | `kea-dhcp4-server`, `kea-ctrl-agent`, `nftables` | `kea-dhcp4.conf`, `kea-ctrl-agent.conf`, `ddns.key`, `nftables.conf` |
| **dns1** | `dns1` | `192.168.10.10/24` | `named` (BIND9 Maestro) | `named.conf.local`, `named.conf.options`, `db.asir.lan`, `db.10.168.192`, `ddns.key`, `transfer.key` |
| **dns2** | `dns2` | `192.168.10.11/24` | `named` (BIND9 Esclavo) | `named.conf.local`, `named.conf.options`, `transfer.key` |
| **cliente**| `cliente`| DHCP (`.100` - `.200`) | `isc-dhcp-client`, `dnsutils`, `curl` | Configurado dinámicamente vía `dhclient` en `eth1` |

---

## 4. Decisiones de Diseño y Problemas Resueltos

Durante el empaquetado y las pruebas reales en VirtualBox con `debian/bookworm64` se resolvieron los siguientes puntos críticos:

### A. Nomenclatura real de interfaces en `debian/bookworm64` (`eth1` vs `enp0s8`)
En la box oficial `debian/bookworm64`, las tarjetas de red se registran en el kernel como `eth0` (NAT de Vagrant, gestión SSH) y `eth1` (red interna `red_asir`), manteniendo `enp0s3` y `enp0s8` únicamente como nombres alternativos (*altnames* de `iproute2`).  
El servicio `kea-dhcp4` consulta los nombres primarios del sistema mediante `getifaddrs()` y rechazaba `"enp0s8"` al arrancar. Por ello:
* El `Vagrantfile` configura de forma estática y persistente `/etc/network/interfaces` usando **`eth0`** y **`eth1`**, con `auto_config: false` en Vagrant para evitar interferencias.
* Durante el aprovisionamiento de `kea1` y `kea2`, se sustituye automáticamente la referencia de interfaz a **`"eth1"`** en `/etc/kea/kea-dhcp4.conf`.

### B. Coexistencia de VIP (`.1`) e IP física de clúster (`.2`) en `kea1`
`kea1` actúa simultáneamente como puerta de enlace de la red (`192.168.10.1`, anunciada en `option-data` `routers`) y como nodo primario de HA (`http://192.168.10.2:8001/`). En `/etc/network/interfaces` de `kea1` se configura `192.168.10.2/24` como IP principal de `eth1` y se añade `192.168.10.1/24` como etiqueta secundaria (`eth1:vip`) al levantar la interfaz.

### C. Habilitación de `multi-threading` global en Kea 2.2.0 para el listener HA (`:8001`)
La librería `libdhcp_ha.so` está configurada con `"http-dedicated-listener": true` para abrir el socket HTTP en `192.168.10.2:8001` (`kea1`) y `192.168.10.3:8001` (`kea2`). Sin embargo, en **Kea 2.2.0** el listener dedicado **no se inicia** si no está habilitado el bloque `"multi-threading"` en la raíz de `"Dhcp4"`. Se añadió:
```json
"multi-threading": {
  "enable-multi-threading": true,
  "thread-pool-size": 4,
  "packet-queue-size": 28
}
```
en `configs/kea1/kea-dhcp4.conf` y `configs/kea2/kea-dhcp4.conf`, logrando que ambos nodos abran el puerto `8001`, intercambien *heartbeats* cada 10s y sincronicen la tabla de concesiones.

### D. Permisos estrictos de BIND9, DDNS y `nftables`
* **BIND9**: Las claves TSIG (`/etc/bind/*.key`) tienen propietario `root:bind` y permisos `0640`. En `dns1`, `/var/lib/bind` tiene permisos `0775` para que el usuario `bind` pueda crear y actualizar los ficheros de diario (`.jnl`) de las zonas dinámicas. En `dns2`, `/var/cache/bind` pertenece a `bind:bind` para almacenar las copias transferidas.
* **Kea**: `/etc/kea`, `/var/lib/kea` y `/run/kea` pertenecen a `_kea:_kea`.
* **NAT (`nftables`)**: Se adaptó la regla de `postrouting` en `kea1` a `oifname "eth0" masquerade` para evitar depender de una IP estática de salida heredada del entorno original.

### E. Obtención de concesión DHCP en `cliente`
El aprovisionamiento del cliente usa `timeout 15 dhclient -1 -v eth1` en un bucle de hasta 5 reintentos para tolerar posibles demoras de arranque de Kea y evitar bloqueos si el servicio aún está inicializando.

---

## 5. Verificación del Sistema

Todas las funcionalidades han sido probadas en vivo tras el despliegue completo con `vagrant up`:
* **`vagrant validate`**: Sintaxis del `Vagrantfile` validada sin errores.
* **`./verificar.sh`**: **34 de 34 comprobaciones superadas (0 fallos)**.
* **DDNS + IXFR**: Comprobada la creación automática de registros `A`, `PTR` y `DHCID` para `cliente.asir.lan` (`192.168.10.100`) en `dns1` y su replicación inmediata hacia `dns2`.
* **Failover HA**: Comprobada la caída controlada de `kea1`, la transición de `kea2` a `PARTNER-DOWN`, la renovación DHCP servida por `kea2` (`192.168.10.3`) y la resincronización automática al recuperar `kea1` (`1.917 ms`).

El registro completo de salidas reales se encuentra en [`COMPROBACIONES.md`](COMPROBACIONES.md).
