# Red de Empresa Automatizada con Vagrant (DHCP + DNS en Alta Disponibilidad)

> **¿Qué es este proyecto explicado de forma sencilla?**  
> Este proyecto crea automáticamente, con un solo comando, **5 ordenadores virtuales** conectados entre sí dentro de tu equipo:  
> - **2 servidores que reparten direcciones IP** automáticamente a los equipos que se conectan (si uno se apaga o falla, el otro sigue trabajando sin que nadie lo note).  
> - **2 servidores que traducen nombres a direcciones IP** (como una agenda telefónica de la red, con copia de seguridad automática entre ambos).  
> - **1 ordenador cliente** que se conecta a la red para comprobar que todo funciona de verdad.

---

## Índice

1. [¿Qué incluye este repositorio?](#1-qué-incluye-este-repositorio)
2. [Requisitos antes de empezar](#2-requisitos-antes-de-empezar)
3. [Puesta en marcha paso a paso](#3-puesta-en-marcha-paso-a-paso)
4. [Cómo comprobar que todo funciona](#4-cómo-comprobar-que-todo-funciona)
5. [Consultas y comandos útiles](#5-consultas-y-comandos-útiles)
6. [Esquema de los 5 equipos](#6-esquema-de-los-5-equipos)
7. [Preguntas Frecuentes (FAQ) y Soluciones](#7-preguntas-frecuentes-faq-y-soluciones)

---

## 1. ¿Qué incluye este repositorio?

| Archivo o Carpeta | Para qué sirve |
| :--- | :--- |
| **`arrancar.sh`** | Botón de "encendido automático": enciende los 5 equipos en el orden correcto y comprueba que todo funcione. |
| **`verificar.sh`** | Revisa automáticamente 34 puntos del sistema y te dice `[PASS]` (todo bien) o `[FAIL]` (si algo falló). |
| **`Vagrantfile`** | La "receta" que le dice a VirtualBox cómo crear e instalar los 5 ordenadores virtuales. |
| **`configs/`** | Los archivos de configuración reales que usan los servidores de IP (Kea) y de nombres (BIND9). |
| **[`COMPROBACIONES.md`](COMPROBACIONES.md)** | **Capturas de pantalla y pruebas reales** que demuestran que todo funciona (incluyendo prueba de caída). |
| **[`INSTRUCCIONES.md`](INSTRUCCIONES.md)** | Guía detallada con todas las pruebas manuales paso a paso. |
| **[`DOCUMENTACION.md`](DOCUMENTACION.md)** | Memoria técnica completa (arquitectura, seguridad y decisiones técnicas). |

---

## 2. Requisitos antes de empezar

Solo necesitas tener instalados estos **2 programas gratuitos** en tu ordenador (Linux, Windows o macOS):

1. **VirtualBox** (el programa que crea los ordenadores virtuales).
2. **Vagrant** (el programa que automatiza la instalación sin tener que hacerlo a mano).

---

## 3. Puesta en marcha paso a paso

### Paso 1: Descargar el proyecto y abrir la terminal
Descarga este repositorio (botón verde **Code → Download ZIP**, o con `git clone`) y abre una terminal dentro de la carpeta del proyecto.

### Paso 2: Encender todo automáticamente
Escribe estos dos comandos y pulsa **Enter**:

```bash
chmod +x arrancar.sh verificar.sh
./arrancar.sh
```

> ⏱️ **Nota:** La primera vez tardará unos **4 o 5 minutos** porque descarga el sistema Debian e instala los programas dentro de cada equipo virtual. Las siguientes veces arrancará en segundos.

Si prefieres encender los equipos manualmente uno a uno:
```bash
vagrant up dns1 dns2   # 1º: Los servidores de nombres (DNS)
vagrant up kea1 kea2   # 2º: Los servidores de IP (DHCP en alta disponibilidad)
vagrant up cliente     # 3º: El ordenador de pruebas
```

---

## 4. Cómo comprobar que todo funciona

Al terminar `./arrancar.sh`, se ejecutará automáticamente `./verificar.sh` y verás un resumen como este en pantalla (**34 de 34 pruebas superadas**):

![Verificación automática del laboratorio (34/34 PASS)](./capturas/01_verificar_sh.png)

Puedes ver el resto de capturas (concesión de IP en el cliente, actualización automática de nombres DNS y prueba de caída de un servidor) en **[`COMPROBACIONES.md`](COMPROBACIONES.md)**.

---

## 5. Consultas y comandos útiles

Aquí tienes los comandos más habituales para consultar el estado o moverte por los equipos:

| Qué quieres hacer | Comando a escribir |
| :--- | :--- |
| **Ver qué equipos están encendidos o apagados** | `vagrant status` |
| **Ejecutar todas las comprobaciones de golpe** | `./verificar.sh` |
| **Entrar dentro de un equipo virtual** (ej. el cliente) | `vagrant ssh cliente` |
| **Ver qué IP recibió el cliente** | `vagrant ssh cliente -c "ip -4 addr show eth1"` |
| **Preguntar al DNS por un nombre** (ej. `cliente.asir.lan`) | `vagrant ssh cliente -c "dig @192.168.10.10 cliente.asir.lan +short"` |
| **Ver la lista de IPs entregadas por el servidor** | `vagrant ssh kea1 -c "cat /var/lib/kea/kea-leases4.csv"` |
| **Apagar todos los equipos** (sin borrar nada) | `vagrant halt` |
| **Volver a encenderlos otro día** | `vagrant up` |
| **Borrar todo por completo** (liberar espacio en disco) | `vagrant destroy -f` |

---

## 6. Esquema de los 5 equipos

```text
                       [ RED INTERNA PRIVADA: red_asir (192.168.10.0/24) ]
                                                │
         ┌───────────────────┬──────────────────┼──────────────────┬──────────────────┐
         ▼                   ▼                  ▼                  ▼                  ▼
    ┌──────────┐        ┌──────────┐       ┌──────────┐       ┌──────────┐       ┌──────────┐
    │   kea1   │        │   kea2   │       │   dns1   │       │   dns2   │       │ cliente  │
    │ 10.1/10.2│        │ 10.3     │       │ 10.10    │       │ 10.11    │       │ .100-.200│
    │ Principal│◄──────►│ Respaldo │       │ Maestro  │◄──────►│ Esclavo  │       │ Pruebas  │
    └──────────┘        └──────────┘       └──────────┘        └──────────┘       └──────────┘
```

| Nombre | Dirección IP | Función en lenguaje sencillo |
| :--- | :--- | :--- |
| **`kea1`** | `192.168.10.1` y `.2` | **Repartidor de IPs principal** y puerta de salida de la red. Apunta los nombres nuevos en el DNS. |
| **`kea2`** | `192.168.10.3` | **Repartidor de IPs de respaldo**. Copia todo lo que hace `kea1` y toma el relevo si `kea1` falla. |
| **`dns1`** | `192.168.10.10` | **Agenda de nombres principal** (`asir.lan`). Guarda qué IP tiene cada equipo. |
| **`dns2`** | `192.168.10.11` | **Agenda de nombres secundaria**. Recibe una copia automática y cifrada desde `dns1`. |
| **`cliente`** | `192.168.10.100` *(auto)* | **Equipo de prueba**. Pide una IP al arrancar y verifica que puede navegar y preguntar nombres. |

---

## 7. Preguntas Frecuentes (FAQ) y Soluciones

### 1. ¿Por qué el `cliente` tiene 2 tarjetas de red (`eth0` y `eth1`) si la red interna es solo una?
* **Motivo:** Vagrant necesita obligatoriamente la primera tarjeta (`eth0`) para poder conectarse por SSH desde tu ordenador y configurar las máquinas automáticamente. No se puede quitar sin romper Vagrant.
* **Solución / Comprobación:** Todo el tráfico del laboratorio circula únicamente por la segunda tarjeta (`eth1`, conectada a `red_asir`), que es la que recibe la IP `192.168.10.100` del servidor Kea. Puedes comprobarlo con:
  ```bash
  vagrant ssh cliente -c "ip -4 addr show eth1"
  ```

### 2. El `cliente` arranca pero no tiene IP `192.168.10.x` en `eth1`. ¿Qué hago?
* **Motivo:** Si encendiste las 5 máquinas a la vez con `vagrant up`, puede que el cliente haya terminado de arrancar antes de que `kea1` estuviera listo para responder.
* **Solución:** Pide una IP nueva manualmente desde tu terminal con:
  ```bash
  vagrant ssh cliente -c "sudo dhclient -r eth1 && sudo dhclient -1 -v eth1"
  ```

### 3. ¿Cómo compruebo de verdad que el servidor de respaldo (`kea2`) funciona si `kea1` se rompe?
* **Solución:** Puedes simular una caída real en 4 pasos:
  ```bash
  # 1. Apagar el servicio DHCP en kea1
  vagrant ssh kea1 -c "sudo systemctl stop kea-dhcp4-server"

  # 2. Esperar 35 segundos a que kea2 detecte la caída y tome el control
  sleep 35

  # 3. Pedir IP desde el cliente (verás que responde 192.168.10.3, que es kea2)
  vagrant ssh cliente -c "sudo dhclient -r eth1 && sudo dhclient -1 -v eth1"

  # 4. Volver a encender kea1 (recuperará los datos automáticamente en milisegundos)
  vagrant ssh kea1 -c "sudo systemctl start kea-dhcp4-server"
  ```

### 4. Al ejecutar `./verificar.sh` me sale `[FAIL]` en algo. ¿Cómo lo arreglo rápido?
* **Solución:** Lo más común es que alguna máquina estuviera apagada o un servicio tardase en iniciar. Revisa qué equipos están encendidos con `vagrant status`, espera 15 segundos y vuelve a lanzar `./verificar.sh`. Si el fallo persiste en una máquina concreta (por ejemplo `kea1`), vuelve a aplicar su configuración sin borrar nada con:
  ```bash
  vagrant provision kea1
  ```

### 5. ¿Qué pasa si apago mi ordenador? ¿Pierdo todo lo configurado?
* **Motivo:** No pierdes nada, pero antes de apagar tu ordenador conviene cerrar las máquinas virtuales limpiamente para no corromper los discos.
* **Solución:** Ejecuta `vagrant halt` antes de apagar tu PC. Cuando vuelvas a encenderlo, entra en la carpeta y ejecuta `vagrant up`.

### 6. ¿Cómo elimino todo para empezar de cero o liberar espacio en disco?
* **Solución:** Ejecuta el siguiente comando dentro de la carpeta del proyecto:
  ```bash
  vagrant destroy -f
  ```
  Esto borra las 5 máquinas virtuales de VirtualBox, pero **conserva intactos** todos tus archivos de configuración y scripts para volver a crearlas cuando quieras con `./arrancar.sh`.
