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
header ethernet_t {
    bit<48> dstAddr;
    bit<48> srcAddr;
    bit<16> etherType;
}

struct headers_t {
    ethernet_t ethernet;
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
			multicast;
			enviar;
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
    	tabla_forwarding.apply();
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
    }
}

V1Switch(MyParser(),
         MyVerifyChecksum(),
         MyIngress(),
         MyEgress(),
         MyComputeChecksum(),
         MyDeparser()) main;
