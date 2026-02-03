#!/bin/bash

# ==============================================================================
#  NAVEGADOR TERMINAL - maps.sh
#  Estilo minimalista (sin colores ANSI)
# ==============================================================================

# ------------------------------------------------------------------------------
#  ASCII ART & UTILS
# ------------------------------------------------------------------------------

mostrar_banner() {
    clear
    echo "============================================="
    echo "          NAVEGADOR DE TERMINAL              "
    echo "============================================="
    echo ""
}

# Flechas ASCII
arrow_straight() {
    echo "      ^      "
    echo "      |      "
    echo "      |      "
    echo "      |      "
    echo "      |      "
}

arrow_right() {
    echo "             "
    echo "      .----> "
    echo "      |      "
    echo "      |      "
    echo "      |      "
}

arrow_left() {
    echo "             "
    echo " <----.      "
    echo "      |      "
    echo "      |      "
    echo "      |      "
}

arrow_finish() {
    echo "   [DESTINO] "
    echo "     \ /     "
    echo "    --X--    "
    echo "     / \     "
    echo "             "
}

esperar_enter() {
    echo ""
    echo "Presiona ENTER para continuar..."
    read
}

check_dependencies() {
    if ! command -v jq &> /dev/null; then
        echo "Error: 'jq' no está instalado. Instálalo con 'sudo apt install jq'."
        exit 1
    fi
    if ! command -v curl &> /dev/null; then
        echo "Error: 'curl' no está instalado."
        exit 1
    fi
    if ! command -v telnet &> /dev/null; then
        echo "Error: 'telnet' no está instalado. Instálalo con 'sudo apt install telnet'."
        exit 1
    fi
}

# ------------------------------------------------------------------------------
#  API FUNCTIONS
# ------------------------------------------------------------------------------

# Obtener coordenadas desde texto (Nominatim)
get_coords() {
    local query="$1"
    # Codificar URL manualmente lo básico (espacios)
    query="${query// /%20}"
    local response=$(curl -s -A "BashMaps/1.0" "https://nominatim.openstreetmap.org/search?q=${query}&format=json&limit=1")
    
    local lat=$(echo "$response" | jq -r '.[0].lat')
    local lon=$(echo "$response" | jq -r '.[0].lon')
    local disp=$(echo "$response" | jq -r '.[0].display_name')

    if [ "$lat" == "null" ] || [ -z "$lat" ]; then
        return 1
    fi
    echo "$lat $lon $disp"
}

# Obtener ubicación precisa vía navegador (Servidor Bash 100% - Netcat)
get_precise_location() {
    # Verificar netcat
    if ! command -v nc &> /dev/null; then
        echo "Error: 'nc' no encontrado. Instala netcat-openbsd o similar." >&2
        return 1
    fi

    # Puertos aleatorios para evitar conflictos si se ejecuta rápido varias veces
    # (Manteniendo rango alto)
    local PORT_WEB=$(( 10000 + RANDOM % 10000 ))
    local PORT_DATA=$(( PORT_WEB + 1 ))
    
    local HTML_FILE="/tmp/bashmaps_loc_${RANDOM}.html"

    # Preparar el HTML que se servirá
    # Usamos image beacon para enviar datos al otro puerto (cross-origin safe for write-only)
    cat <<EOF > "$HTML_FILE"
HTTP/1.1 200 OK
Content-Type: text/html

<!DOCTYPE html>
<html>
<head><title>BashMaps Loc</title></head>
<body style="background:#1a1b26;color:#a9b1d6;text-align:center;padding-top:50px;font-family:monospace;">
    <h1>📍 BashMaps</h1>
    <p>Conectando con satélites...</p>
    <div id="status">Solicitando permiso...</div>
    <script>
        function send(lat, lon) {
            document.getElementById('status').innerText = "¡Ubicación enviada! Cerrando...";
            // Image beacon al puerto de datos
            var img = new Image();
            img.src = 'http://localhost:$PORT_DATA/?lat=' + lat + '&lon=' + lon;
            
            // Intentar cerrar tras breve pausa
            setTimeout(function() {
                window.open('', '_self', '');
                window.close();
            }, 500);
        }

        if (navigator.geolocation) {
            navigator.geolocation.getCurrentPosition(
                (p) => { send(p.coords.latitude, p.coords.longitude); },
                (e) => { document.getElementById('status').innerText = "Error: " + e.message; },
                {enableHighAccuracy: true, timeout: 10000}
            );
        } else {
            document.getElementById('status').innerText = "No soportado.";
        }
    </script>
</body>
</html>
EOF

    # 1. Iniciar servidor WEB (Servir HTML una vez) en segundo plano
    # -l: listen, -p: port, -q 1: quit after EOF (OpenBSD netcat)
    # Si es GNU netcat, -c pudiera ser necesario, pero Ubuntu suele traer OpenBSD nc.
    # Redirigimos stderr para que no moleste.
    cat "$HTML_FILE" | nc -l -p $PORT_WEB -q 1 > /dev/null 2>&1 &
    local PID_WEB=$!

    # 2. Abrir navegador apuntando a localhost
    # Esto hace que el navegador guarde el permiso para "localhost"
    sleep 0.5
    xdg-open "http://localhost:$PORT_WEB" > /dev/null 2>&1

    # 3. Escuchar datos en el puerto DATA
    # Esperamos la respuesta (el request HTTP GET /?lat=... que hace la imagen)
    local response=$(timeout 20 nc -l -p $PORT_DATA)
    
    # Limpieza
    rm "$HTML_FILE"
    # Asegurar que matamos el servidor web si quedó colgado
    kill $PID_WEB 2>/dev/null

    local regex="lat=([-0-9.]+)&lon=([-0-9.]+)"
    if [[ "$response" =~ $regex ]]; then
        local lat="${BASH_REMATCH[1]}"
        local lon="${BASH_REMATCH[2]}"
        
        # Reverse Geocoding
        # Solicitamos 'addressdetails=1' para tener los campos separados (ciudad, calle, etc)
        local geo_json=$(curl -s "https://nominatim.openstreetmap.org/reverse?format=json&lat=${lat}&lon=${lon}&addressdetails=1")
        
        local disp=$(echo "$geo_json" | jq -r '.display_name')
        # Intentamos capturar la ciudad, o pueblo, o villa...
        local city_clean=$(echo "$geo_json" | jq -r '.address.city // .address.town // .address.village // .address.municipality // ""')
        
        # Devolvemos separado por pipe para facilitar el parseo con espacios
        echo "$lat|$lon|$city_clean|$disp"
        return 0
    else
        return 1
    fi
}

# ------------------------------------------------------------------------------
#  MAIN LOGIC
# ------------------------------------------------------------------------------

# ------------------------------------------------------------------------------
#  MODOS DE FUNCIONAMIENTO
# ------------------------------------------------------------------------------

modo_mapscii() {
    clear
    echo "Iniciando Mapscii (Mapa Interactivo ASCII)..."
    echo "---------------------------------------------"
    echo "Controles:"
    echo " - Flechas: Moverse"
    echo " - A/Z: Zoom In/Out"
    echo " - Q: Salir"
    echo "---------------------------------------------"
    echo "Conectando a mapscii.me..."
    sleep 2
    telnet mapscii.me
    mostrar_menu_principal
}

modo_ruta() {
    check_dependencies
    mostrar_banner

    # 1. ORIGEN
    echo "CONFIGURACIÓN DEL VIAJE"
    echo "-----------------------"
    echo "¿Deseas detectar tu ubicación actual automáticamente? (s/n)"
    read -p "> " usar_auto

    lat_org=""
    lon_org=""
    name_org=""
    city_suggestion=""

    if [[ "$usar_auto" == "s" || "$usar_auto" == "S" ]]; then
        echo "Abriendo navegador para detectar ubicación precisa..."
        info=$(get_precise_location)
        if [ $? -eq 0 ]; then
            # Parseamos usando IFS y read para manejar espacios correctamente
            IFS='|' read -r lat_try lon_try city_try name_try <<< "$info"

            echo "Ubicación detectada: $name_try"
            echo "COORDENADAS: $lat_try, $lon_try"
            echo ""
            echo "AVISO: La precisión en PC depende del WiFi y no siempre es exacta."
            echo "¿Es esta ubicación correcta? (s/n)"
            read -p "> " confirm_auto
            
            if [[ "$confirm_auto" == "s" || "$confirm_auto" == "S" ]]; then
                lat_org=$lat_try
                lon_org=$lon_try
                name_org=$name_try
            else
                echo "Entendido. Vamos a corregirla."
                usar_auto="n"
                city_suggestion="$city_try"
            fi
        else
            echo "No se pudo detectar la ubicación."
            usar_auto="n"
        fi
    fi

    if [[ "$usar_auto" != "s" && "$usar_auto" != "S" ]]; then
        while [ -z "$lat_org" ]; do
            echo "Introduce tu ubicación de origen (Ciudad, Calle, etc.):"
            if [ -n "$city_suggestion" ]; then
                # Pre-rellenamos SOLO la ciudad para facilitar
                read -e -i "$city_suggestion, " -p "> " input_org
            else
                read -p "> " input_org
            fi
            info=$(get_coords "$input_org")
            if [ $? -eq 0 ]; then
                # coords are returned as "lat lon display name..." from get_coords (old function)
                lat_org=$(echo "$info" | awk '{print $1}')
                lon_org=$(echo "$info" | awk '{print $2}')
                name_org=$(echo "$info" | cut -d' ' -f3-)
                echo "Origen encontrado: $name_org"
            else
                echo "No se encontró el lugar. Intenta ser más específico."
            fi
        done
    fi

    echo ""

    # 2. DESTINO
    lat_dst=""
    lon_dst=""
    name_dst=""

    while [ -z "$lat_dst" ]; do
        echo "Introduce tu destino:"
        read -p "> " input_dst
        info=$(get_coords "$input_dst")
        if [ $? -eq 0 ]; then
            lat_dst=$(echo "$info" | awk '{print $1}')
            lon_dst=$(echo "$info" | awk '{print $2}')
            name_dst=$(echo "$info" | cut -d' ' -f3-)
            echo "Destino encontrado: $name_dst"
        else
            echo "No se encontró el lugar."
        fi
    done

    echo ""
    echo "Calculando ruta..."
    # OSRM expects lon,lat
    route_url="http://router.project-osrm.org/route/v1/driving/${lon_org},${lat_org};${lon_dst},${lat_dst}?steps=true&overview=false"
    route_json=$(curl -s -A "BashMaps/1.0" "$route_url")

    code=$(echo "$route_json" | jq -r '.code')
    if [ "$code" != "Ok" ]; then
        echo "Error al calcular la ruta."
        read -p "Presiona ENTER para volver al menú..."
        return
    fi

    # Extraer pasos
    echo "$route_json" > /tmp/maps_route.json

    num_steps=$(jq '.routes[0].legs[0].steps | length' /tmp/maps_route.json)
    total_dist=$(jq '.routes[0].distance' /tmp/maps_route.json) # metros
    total_dur=$(jq '.routes[0].duration' /tmp/maps_route.json) # segundos

    echo "Ruta calculada."
    echo "Distancia total: $(( ${total_dist%.*} / 1000 )) km"
    echo "Tiempo estimado: $(( ${total_dur%.*} / 60 )) min"
    esperar_enter

    # 3. NAVEGACIÓN
    for (( i=0; i<$num_steps; i++ )); do
        mostrar_banner
        
        modifier=$(jq -r ".routes[0].legs[0].steps[$i].maneuver.modifier" /tmp/maps_route.json)
        type=$(jq -r ".routes[0].legs[0].steps[$i].maneuver.type" /tmp/maps_route.json)
        name=$(jq -r ".routes[0].legs[0].steps[$i].name" /tmp/maps_route.json)
        dist=$(jq -r ".routes[0].legs[0].steps[$i].distance" /tmp/maps_route.json)
        
        # Textos
        instruction=""
        if [ "$name" == "null" ] || [ -z "$name" ]; then name="la calle"; fi
        
        # Simplificación de instrucciones
        case "$type" in
            "depart") instruction="Sal hacia $name" ;;
            "arrive") instruction="Has llegado a tu destino" ;;
            "turn") instruction="Gira a la $modifier hacia $name" ;;
            "new name") instruction="Continúa por $name" ;;
            "roundabout") instruction="En la rotonda, toma la salida ($modifier)" ;;
            *) instruction="Continúa hacia $name ($type)" ;;
        esac

        # Visualización Flecha
        echo "PASO $((i+1)) / $num_steps"
        echo "---------------------------------------------"
        echo ""
        
        case "$modifier" in
            "left"|"slight left"|"sharp left")
                arrow_left
                ;;
            "right"|"slight right"|"sharp right")
                arrow_right
                ;;
            *)
                if [ "$type" == "arrive" ]; then
                    arrow_finish
                else
                    arrow_straight
                fi
                ;;
        esac
        
        echo ""
        echo "INSTRUCCIÓN: $instruction"
        echo "DISTANCIA: ${dist%.*} metros"
        echo "---------------------------------------------"
        echo ""
        
        remaining_steps=$(( num_steps - i - 1 ))
        echo "Faltan $remaining_steps pasos para llegar."
        
        if [ "$type" != "arrive" ]; then
            read -p "[ENTER] Siguiente paso..."
        else
            read -p "[ENTER] Finalizar viaje..."
        fi
    done

    rm /tmp/maps_route.json
    echo "¡Viaje finalizado!"
    esperar_enter
    mostrar_menu_principal
}

# ------------------------------------------------------------------------------
#  MENÚ PRINCIPAL
# ------------------------------------------------------------------------------

mostrar_menu_principal() {
    clear
    echo "============================================="
    echo "          NAVEGADOR DE TERMINAL              "
    echo "============================================="
    echo ""
    echo "1. Calcular Ruta (Texto paso a paso)"
    echo "2. Explorar Mapa Interactivo (Mapscii)"
    echo "3. Salir"
    echo ""
    echo "Selecciona una opción:"
    read -p "> " opcion

    case $opcion in
        1) modo_ruta ;;
        2) modo_mapscii ;;
        3) exit 0 ;;
        *) mostrar_menu_principal ;;
    esac
}

# START
mostrar_menu_principal
