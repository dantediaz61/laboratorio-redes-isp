Hacer ping desde pc_admin4 hacia 10.51.0.1 y observar que no se reciben replys de ping
Si se quiere conectar luego a pc_admin4, reiniciar el laboratorio y añadir en commands.txt de p4sw1:
1. añadir una linea: table_add MyIngress.tabla_forwarding MyIngress.enviar 00:00:00:00:00:05 => 5
2. añadir el 5 al final del mc_node_create

Sino se quiere reiniciar (es más fácil reiniciar):
1. hacer del simple_switch_CLI: table_dump tabla_forwarding y ver el Dumping entry de MyIngress.multicast (para nosotros es 4)
2. hacer: table_delete tabla_forwarding <Dumping entry>
3. hacer:
	3.1: mc_mgrp_create 2
	3.2: mc_node_create 0 1 2 3 4 5
	3.3: mc_node_associate 2 1
4. table_add tabla_forwarding multicast ff:ff:ff:ff:ff:ff => 2
5. table_add tabla_forwarding enviar 00:00:00:00:00:05 => 5