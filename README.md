# Laboratorio de red de ISP con múltiples clientes

Red de un proveedor de Internet (ISP) emulada con **Kathará**: backbone con **OSPF** (FRR), salida a Internet, tres clientes con **NAT**, una DMZ y una LAN corporativa con **switches programables en P4** 
que aplican reenvío Ethernet, una política de acceso para invitados y **port security**.

El laboratorio final ([`parte3/`](parte3/)) levanta **33 dispositivos** y el resto de las carpetas documenta, paso a paso, cómo se llegó a él, con capturas de tráfico que validan cada decisión.

> Proyecto académico de **Redes de Computadoras** (Facultad de Ingeniería, UdelaR, 2026), realizado en equipo. Los laboratorios base y la letra fueron provistos por el curso; la configuración, el direccionamiento, 
los programas P4 y las pruebas son del equipo.

---

## Qué se trabajó

| Área | Qué se hizo |
|---|---|
| **Ruteo dinámico** | OSPF en área única sobre 8 routers FRR: ajuste de costos, ruta por defecto (`default-information originate`), redistribución de rutas estáticas e interfaces pasivas hacia clientes. |
| **Convergencia** | Medición del tiempo de recuperación ante la caída de un enlace y análisis de la secuencia de mensajes OSPF (Hello, LSU, LSAck, dead interval). |
| **Ingeniería de tráfico** | Costos para forzar un camino principal y caminos de respaldo ante fallas, verificados con `traceroute`. |
| **Direccionamiento** | Plan con VLSM: `/30` para enlaces punto a punto, prefijo mínimo por cantidad de hosts en cada LAN y bloque público para servidores y DMZ. |
| **NAT y firewall** | `MASQUERADE` con `iptables` en los routers de cliente para salir a Internet con direcciones públicas. |
| **Switching en P4** | Reenvío por tabla MAC → puerto, broadcast con grupos de multicast, poda del puerto de entrada y contadores de ingreso, egreso y descarte. |
| **Seguridad** | Política para invitados (solo gateway y servidor web en TCP 80/443), port security (par puerto + MAC autorizado, con contador de violaciones) y filtros en el borde con Internet. |
| **Diagnóstico** | Validación con `ping`, `traceroute`, `tcpdump`/Wireshark, `vtysh` y `simple_switch_CLI`. |

---

## Topología final (Parte 3)

```mermaid
graph LR
  subgraph Internet
    pcint["pcint<br/>8.8.8.8"] --- rint
  end

  subgraph ISP["Backbone del ISP (OSPF, área 0)"]
    r1 --- r2
    r1 --- r3
    r2 --- r3
    r2 --- r4
    r2 --- r5
    r3 --- r5
    r4 --- r5
    r4 --- r6
    r5 --- r6
    r1 --- r7
    r3 --- r7
    r7 --- r8
  end

  rint --- r1
  rint --- r6

  subgraph A["Cliente A"]
    rcla --- p4sw1 & p4sw2 & p4sw3 & p4sw4
    p4sw1 --- admin["pc_admin1-4"]
    p4sw2 --- dev["pc_dev1-3"]
    p4sw3 --- guest["pc_guest1-3"]
    p4sw4 --- srv1["srv1 (web)"]
  end

  subgraph B["Cliente B"]
    rclb --- lanb["pcb1-3"]
    rclb --- srvb["srvb (web, DMZ)"]
  end

  subgraph C["Cliente C"]
    rclc --- pcc1
  end

  r3 --- rcla
  r5 --- rclb
  r8 --- rclc
```

### Direccionamiento

| Red | Prefijo | Notas |
|---|---|---|
| Backbone del ISP | `172.16.0.8/30` … `172.16.0.52/30` | 12 enlaces `/30` contiguos y privados; no se anuncian hacia Internet |
| Enlaces con Internet | `198.51.100.0/30` (rint–r1), `198.51.100.4/30` (rint–r6) | Públicos y separados del backbone (ver [mejora posterior a la defensa](#mejora-posterior-a-la-defensa-borde-con-internet)) |
| Enlace r5 – rclB | `203.0.113.0/30` | Público |
| Enlace r3 – rclA | `203.0.113.8/30` | Público |
| Enlace r8 – rclC | `203.0.113.12/30` | Público |
| DMZ del Cliente B | `203.0.113.16/29` | rclB `.17`, srvb `.18`; `.19`–`.22` libres para otro servidor |
| Servidores del Cliente A | `203.0.113.32/27` | rclA `.33`, srv1 `.34` |
| A · Administración | `10.51.0.0/26` | Hasta 31 hosts; sale con NAT |
| A · Desarrollo | `10.51.0.128/25` | Hasta 62 hosts; sale con NAT |
| A · Invitados | `10.51.2.0/23` | Hasta 256 hosts; solo acceden al gateway y a srv1 |
| B · LAN | `10.51.0.0/25` | Hasta 100 hosts; sale con NAT |
| C · LAN | `10.10.10.0/24` | Sale con NAT |

Las redes privadas de A y B se solapan a propósito: cada cliente es independiente, el NAT las oculta y el ISP solo enruta direcciones públicas, así que no hay conflicto.

---

## Estructura del repositorio

Cada carpeta es un laboratorio de Kathará independiente. Las que tienen pruebas incluyen un `README.txt` con los pasos y una carpeta `capturas/` con los `.pcap` e imágenes de los resultados.

| Carpeta | Tema | Qué muestra |
|---|---|---|
| [`parte1/`](parte1/) | Ruteo estático y NAT | Rutas estáticas en el ISP; captura del NAT de rclB a ambos lados del router. |
| [`parte1.2/`](parte1.2/) | OSPF | Arranque de OSPF capturado en r1 (Hello, DBD, LSR, LSU, LSAck); LSDB idéntica en r3 y r5 (18 LSA) con tablas de forwarding distintas. |
| [`parte1.3/`](parte1.3/) | Convergencia ante fallas | Caída de un enlace durante un `ping`: recuperación promedio de **1,22 s** en 5 repeticiones. |
| [`parte1.4/`](parte1.4/) | Expansión del ISP | Nuevo POP (r7, r8) y Cliente C; r1 aprende la ruta al nuevo cliente en **≈ 7,6 s**. |
| [`parte1.5/`](parte1.5/) | Ingeniería de caminos | Camino principal en anillo `r1-r2-r4-r6-r5-r3-r1` y desvío por el enlace `r2-r5` ante fallas. |
| [`parte2/`](parte2/) | LAN del Cliente A | Plan VLSM de la LAN y captura de ARP con el switch sin programar. |
| [`parte2.2/`](parte2.2/) | Reenvío Ethernet en P4 | Tabla MAC → puerto, broadcast por multicast y contadores por puerto. |
| [`parte2.3/`](parte2.3/) | Política de invitados | Parser hasta TCP; invitados limitados al gateway y a srv1 en TCP 80/443. |
| [`parte2.4/`](parte2.4/) | Port security | Tabla puerto + MAC; una PC que suplanta otra MAC es descartada y contada. |
| [`parte3/`](parte3/) | Integración | ISP de la 1.4 + Cliente A con los switches de la 2.3 + Clientes B y C, con conectividad completa y el borde con Internet corregido. |

---

## Cómo ejecutarlo

### Requisitos

- [Kathará](https://www.kathara.org/) con Docker.
- Imágenes `kathara/base`, `kathara/frr` y `kathara/p4` (Kathará las descarga la primera vez).

### Levantar un laboratorio

```bash
cd parte3
kathara lstart --noterminals   # sin abrir una terminal por dispositivo
kathara connect r1             # entrar a un dispositivo (salir con exit)
kathara lclean                 # bajar el laboratorio
```

La Parte 3 tiene 33 dispositivos y los 4 switches compilan su programa P4 al arrancar, así que conviene usar `--noterminals` y esperar uno o dos minutos a que terminen de compilar y converja OSPF.

### Algunas pruebas

```bash
# OSPF: vecinos en estado Full y rutas aprendidas
kathara exec r1 -- vtysh -c "show ip ospf neighbor"
kathara exec r1 -- vtysh -c "show ip route"

# Salida a Internet desde cada cliente (pasando por NAT)
kathara exec pcb1 -- traceroute -n 8.8.8.8
kathara exec pc_admin1 -- ping -c 3 8.8.8.8
kathara exec pcc1 -- ping -c 3 8.8.8.8

# Entre clientes, usando las direcciones públicas de los servidores
kathara exec pcc1 -- ping -c 3 203.0.113.34
kathara exec pc_admin1 -- ping -c 3 203.0.113.18

# Política de invitados: el ping a srv1 se descarta (solo pasa TCP 80/443)
kathara exec pc_guest1 -- ping -c 3 203.0.113.34

# Borde con Internet: desde afuera no se alcanza el backbone
kathara exec pcint -- ping -c 3 172.16.0.9
kathara exec r1 -- iptables -L -n -v
```

Para probar la parte TCP de la política, entrar con `kathara connect pc_guest1` y ejecutar `telnet 203.0.113.34 80` (conecta) y `telnet 203.0.113.34 90` (no conecta).

Para los contadores de un switch: `kathara connect p4sw3`, luego `simple_switch_CLI` y por ejemplo `counter_read MyIngress.descartes_por_puerto 2`.

---

## Algunos resultados

**Camino principal en anillo (Parte 1.5).** El `traceroute` de pca1 a srvb recorre el backbone siguiendo el anillo definido con los costos:

![traceroute por el camino principal](parte1.5/capturas/sin-fallas/tracerouteSinFallas.jpg)

**Contadores del switch de invitados (Parte 2.3).** Los descartes del puerto del invitado coinciden con el tráfico bloqueado por la política, como se ve en las capturas:

![contadores de p4sw3](parte2.3/capturas/Contadores.png)

---

## Mejora posterior a la defensa: borde con Internet

En la defensa se señaló que el borde entre el ISP y la red que representa Internet (`rint`) exponía la infraestructura interna: los enlaces con `rint` usaban el mismo rango privado que el backbone, `rint` tenía rutas a todo `172.16.0.0/24` (cualquiera desde afuera podía alcanzar las interfaces de los routers) y r1 y r6 corrían OSPF también hacia Internet, enviando Hellos al exterior.

En [`parte3/`](parte3/) se corrigió así:

| Cambio | Archivos | Por qué |
|---|---|---|
| Enlaces con Internet renumerados a direcciones públicas (`198.51.100.0/30` y `.4/30`) | `rint.startup`, `r1.startup`, `r6.startup` | El direccionamiento interno del ISP no se comparte con el exterior. |
| `rint` solo conoce el bloque público del ISP (`203.0.113.0/24`), con ruta principal por r1 y de respaldo por r6 | `rint.startup` | Desde Internet se llega a los clientes, pero no al backbone. |
| OSPF solo en las interfaces internas, con `passive-interface eth0` | `r1/etc/frr/frr.conf`, `r6/etc/frr/frr.conf` | No se envían Hellos al exterior ni se puede formar una adyacencia desde afuera para inyectar rutas. |
| Filtros `iptables` en r1 y r6 para lo que entra por eth0: se descarta lo dirigido al backbone y lo que llega con origen privado o con el bloque propio | `r1.startup`, `r6.startup` | Defensa en profundidad y antispoofing en el borde. |

Las partes anteriores (`parte1` a `parte1.5`) conservan la configuración original, porque sus capturas corresponden a ella.

---

## Decisiones de diseño y limitaciones

- **Costos OSPF por lado del backbone (1.2):** cada cliente sale a Internet por el borde de su lado (A por r1, B por r6) para no competir por los mismos enlaces.
- **Redundancia del nuevo POP (1.4):** r7 se conecta a r1 y a r3, así sigue alcanzable si cae uno de los dos enlaces.
- **DMZ como `/29`:** deja lugar para al menos un servidor web más sin cambiar el ruteo, porque el prefijo completo ya se anuncia en OSPF.
- **Política stateless (2.3):** cada paquete se evalúa por separado. Por eso un invitado no puede responder un ping que le hagan desde admin, y cualquier segmento hacia srv1:80/443 pasa aunque no sea de una conexión válida. Resolverlo requiere mantener estado (por ejemplo, registros en P4).
- **Invitados identificados por IP de origen:** un invitado podría falsificar su IP. Port security (2.4) cubre la suplantación de MAC, y el siguiente paso sería validar también la IP por puerto.
- **Tablas MAC estáticas:** el plano de control se carga desde `commands.txt`, sin aprendizaje automático de direcciones.
- **Parte 3:** integra los switches de la 2.3; port security (2.4) se demostró en su propio laboratorio.

---

## Autores

Grupo 51 · Redes de Computadoras · FING – UdelaR · 2026

- Ignacio Bozzolo
- Dante Díaz
- Manuel Cortada
