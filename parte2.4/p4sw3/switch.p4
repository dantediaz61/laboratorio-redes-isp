/* Obligatorio 2 - Parte 2: esqueleto del switch P4 (v1model / BMv2).
 *
 * Provisto por el curso: definicion del encabezado Ethernet, parser y
 * deparser. El resto de la logica debe ser implementada por el grupo.
 */
#include <core.p4>
#include <v1model.p4>

/*************************************************************************
 *  Encabezados
 *************************************************************************/
const bit<32> dirIPServidor = 0xCB007122; // 203.0.113.34
const bit<32> cotaSuperiorInvitados = 0x0A3303FF;
const bit<32> cotaInferiorInvitados = 0x0A330200;
const bit<32> puertaEnlaceRCLA= 0x0A330201;

header ethernet_t {
    bit<48> dstAddr;
    bit<48> srcAddr;
    bit<16> etherType;
}

header ipv4_t {
	bit<4> version;
	bit<4> headerLength;
	bit<56> noMeInteresan0;
	bit<8> ttl;
	bit<8> upperLayerProtocol;
	bit<16> noMeInteresan1;
	bit<32> srcAddr;
	bit<32> dstAddr;
	/*Asumimos 0 bits de options,
	en caso contrario, descartamos el paquete*/
}

header tcp_t {
	bit<16> srcPort;
	bit<16> dstPort;
}

struct headers_t {
    ethernet_t ethernet;
	ipv4_t ipv4;
    tcp_t tcp;
}

struct metadata_t {
}

/*************************************************************************
 *  Parser
 *************************************************************************/
parser MyParser(packet_in pkt,
                out headers_t hdr,
                inout metadata_t meta,
                inout standard_metadata_t std_meta) {
    state start {
        pkt.extract(hdr.ethernet);
        transition select(hdr.ethernet.etherType) {
        	0x0800:parse_ipv4;
        	0x0806:accept; 
        	
        	default: accept;
        }
    }
    state parse_ipv4 {
    	pkt.extract(hdr.ipv4);
		transition select(hdr.ipv4.headerLength < 5 || hdr.ipv4.headerLength > 5){
			true: reject;
			false: next;
		}
	}
	state next {


		transition select(hdr.ipv4.upperLayerProtocol) {
			6:parse_tcp;
			
			default: accept;
		}
	}
    state parse_tcp {
    	pkt.extract(hdr.tcp);
    	transition accept;
    }
}

/*************************************************************************
 *  Verificacion de checksum
 *************************************************************************/
control MyVerifyChecksum(inout headers_t hdr, inout metadata_t meta) {
    apply { }
}

/*************************************************************************
 *  Ingress
 *************************************************************************/
control MyIngress(inout headers_t hdr,
                  inout metadata_t meta,
                  inout standard_metadata_t std_meta) {
    counter(8, CounterType.packets_and_bytes) ingresos_por_puerto;
    counter(8, CounterType.packets_and_bytes) descartes_por_puerto;
    counter(8, CounterType.packets_and_bytes) violaciones_port_security;
                  
    action enviar(bit<9> puerto){
    	std_meta.egress_spec = puerto;
    }
    
    action drop(){
    	descartes_por_puerto.count((bit<32>) std_meta.ingress_port);
    	mark_to_drop(std_meta);
    }
    
    action multicast(bit<16> nro_grp){
    	std_meta.mcast_grp = nro_grp;
    }
    
    action mac_autorizada() {
    }
    
    action mac_noAutorizada() {
    	violaciones_port_security.count((bit<32>) std_meta.ingress_port);
    	mark_to_drop(std_meta);
    }
    
    table tabla_portSecurity{
		key = {
			std_meta.ingress_port : exact;
			hdr.ethernet.srcAddr : exact;
		}
		actions = {
			mac_autorizada;
			mac_noAutorizada;
		}
		default_action = mac_noAutorizada;
		size = 1024;
	}
    
	table tabla_forwarding{
		key = {
			hdr.ethernet.dstAddr : exact;
		}
		actions = {
			enviar;
			drop;
		}
		default_action = drop;
		size = 1024;
	}
	
	table tabla_multicast{
		key = {
			hdr.ethernet.srcAddr : exact;
		}
		actions = {
			multicast;
			drop;
		}
		default_action = drop;
		size = 1024;
	}

    apply {
    	ingresos_por_puerto.count((bit<32>) std_meta.ingress_port);
    	if (!tabla_portSecurity.apply().hit) {
    		return;
    	}
    	
    	if (hdr.ethernet.etherType == 0x0806) {
			if (hdr.ethernet.dstAddr == 0xffffffffffff)
				tabla_multicast.apply();
			else
				tabla_forwarding.apply();
		}
		else if (hdr.ethernet.etherType == 0x0800) {
			// El paquete proviene de invitados
			if (hdr.ipv4.srcAddr <= cotaSuperiorInvitados &&
				hdr.ipv4.srcAddr >= cotaInferiorInvitados &&
				hdr.ipv4.srcAddr != puertaEnlaceRCLA) {

				// La MAC de destino debe ser la del router
				if (hdr.ethernet.dstAddr != 0x000000000001)
					drop();

				// La MAC de destino es la del router
				else {
					// No se dirige al rclA ni al srv1
					if (hdr.ipv4.dstAddr != dirIPServidor &&
						hdr.ipv4.dstAddr != puertaEnlaceRCLA)
						drop();

					// Se dirige a rclA o al srv1
					else {
						// Se dirige al router
						if (hdr.ipv4.dstAddr == puertaEnlaceRCLA)
							std_meta.egress_spec = 1;

						// Se dirige al srv1
						else {
							// Lo hace de forma correcta
							if (hdr.ipv4.upperLayerProtocol == 6 &&
								(hdr.tcp.dstPort == 443 ||
								hdr.tcp.dstPort == 80)) {
								std_meta.egress_spec = 1;
							}
							// Protocolo y/o puertos erróneos
							else
								drop();
						}
					}
				}
			}
			// El paquete proviene de un host distinto de Invitados
			// o de la interfaz que da hacia Invitados de rclA
			else
				tabla_forwarding.apply();
		}
		else {
			// Otros protocolos
			drop();
		}
	}
}

/*************************************************************************
 *  Egress
 *************************************************************************/
control MyEgress(inout headers_t hdr,
                 inout metadata_t meta,
                 inout standard_metadata_t std_meta) {
    counter(8, CounterType.packets_and_bytes) egresos_por_puerto;
    
    apply {
    	if (std_meta.egress_port == std_meta.ingress_port) {
    		mark_to_drop(std_meta);
    	} else {
    		egresos_por_puerto.count((bit<32>) std_meta.egress_port);
    	}
    }
}

/*************************************************************************
 *  Calculo de checksum
 *************************************************************************/
control MyComputeChecksum(inout headers_t hdr, inout metadata_t meta) {
    apply { }
}

/*************************************************************************
 *  Deparser
 *************************************************************************/
control MyDeparser(packet_out pkt, in headers_t hdr) {
    apply {
        pkt.emit(hdr.ethernet);
        pkt.emit(hdr.ipv4);
        pkt.emit(hdr.tcp);
    }
}

V1Switch(MyParser(),
         MyVerifyChecksum(),
         MyIngress(),
         MyEgress(),
         MyComputeChecksum(),
         MyDeparser()) main;
