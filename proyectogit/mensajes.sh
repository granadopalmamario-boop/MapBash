#!/bin/bash


PORT_CHAT=4444
PORT_FILE=5555

mostrar_banner() {
    clear
    echo -e "============================================="
    echo -e "      COMUNICADOR UBUNTU - LLIUREX          "
    echo -e "============================================="
}

esperar_enter() {
    echo -e "\nPresiona ENTER para continuar..."
    read
}

# --- CHAT MODE ---
iniciar_servidor_chat() {
    mostrar_banner
    echo -e "[MODO SERVIDOR COMUNICACIÓN]"
    echo -e "Tu dirección IP es:"
    hostname -I | cut -d' ' -f1
    echo -e "Esperando conexión entrante en el puerto $PORT_CHAT..."
    echo -e "Presiona Ctrl+C para salir."
    echo ""
    nc -l -p $PORT_CHAT
}

iniciar_cliente_chat() {
    mostrar_banner
    echo -e "[MODO CLIENTE COMUNICACIÓN]"
    echo -n "Introduce la IP del otro equipo: "
    read ip_destino
    
    if [ -z "$ip_destino" ]; then
        echo -e "Error: Debes introducir una IP."
        esperar_enter
        return
    fi
    
    echo -e "Conectando a $ip_destino:$PORT_CHAT..."
    echo -e "Escribe tu mensaje y pulsa ENTER. Presiona Ctrl+C para salir."
    nc $ip_destino $PORT_CHAT
}

# --- FILE TRANSFER MODE ---
recibir_archivo() {
    mostrar_banner
    echo -e "[MODO RECIBIR ARCHIVO]"
    echo -e "Tu dirección IP es:"
    hostname -I | cut -d' ' -f1
    echo ""
    echo -n "Nombre para guardar el archivo recibido (ej: recibido.txt): "
    read nombre_ar
    
    if [ -z "$nombre_ar" ]; then
        echo -e "Error: Nombre de archivo inválido."
        esperar_enter
        return
    fi
    
    echo -e "Esperando archivo en el puerto $PORT_FILE..."
    echo -e "AVISO: La transferencia finalizará automáticamente cuando el emisor termine."
    
    nc -l -p $PORT_FILE > "$nombre_ar"
    
    if [ $? -eq 0 ]; then
        echo -e "Transferencia completada. Archivo guardado como: $nombre_ar"
    else
        echo -e "Error en la transferencia."
    fi
    esperar_enter
}

enviar_archivo() {
    mostrar_banner
    echo -e "[MODO ENVIAR ARCHIVO]"
    echo -n "Introduce la IP del destinatario: "
    read ip_dest
    
    if [ -z "$ip_dest" ]; then
        echo -e "Error: IP inválida."
        esperar_enter
        return
    fi
    
    echo -n "Ruta del archivo a enviar (ej: /home/usuario/foto.png): "
    read ruta_arch
    
    if [ ! -f "$ruta_arch" ]; then
        echo -e "Error: El archivo no existe."
        esperar_enter
        return
    fi
    
    echo -e "Enviando archivo a $ip_dest:$PORT_FILE..."
    
    # Usamos pv si está instalado para barra de progreso, si no cat
    if command -v pv >/dev/null 2>&1; then
        pv "$ruta_arch" | nc -w 1 $ip_dest $PORT_FILE
    else
        cat "$ruta_arch" | nc -w 1 $ip_dest $PORT_FILE
    fi
    
    echo -e "Archivo enviado."
    esperar_enter
}

# --- MAIN MENU ---
while true; do
    mostrar_banner
    echo -e "Selecciona una opción:"
    echo "1) Iniciar Chat (Servidor - Esperar conexión)"
    echo "2) Unirse a Chat (Cliente - Conectar a otro equipo)"
    echo "3) Recibir Archivo (Esperar envío)"
    echo "4) Enviar Archivo"
    echo "5) Salir"
    echo ""
    echo -n "Opción > "
    read opcion

    case $opcion in
        1) iniciar_servidor_chat ;;
        2) iniciar_cliente_chat ;;
        3) recibir_archivo ;;
        4) enviar_archivo ;;
        5) echo -e "¡Hasta luego!"; exit 0 ;;
        *) echo -e "Opción no válida."; sleep 1 ;;
    esac
done
