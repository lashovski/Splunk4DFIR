#!/bin/bash

# --- AUTOMATED PORTABILITY ENGINE ---
DETECTED_IP=$(hostname -I | awk '{print $1}')
TARGET_IP=${DETECTED_IP:-"0.0.0.0"}

STATIC_WEB_PORT=8000
STATIC_API_PORT=8089
DEFAULT_USER="admin"
DEFAULT_PASS="changeme"

# Function to print access credentials safely
print_access_credentials() {
    local target_ip=$1
    local port=$2
    echo ""
    echo "=========================================================="
    echo "🔐  SPLUNK ACCESS CREDENTIALS"
    echo "=========================================================="
    echo "🌐 URL:         http://${target_ip}:${port}"
    echo "👤 Username:    ${DEFAULT_USER}"
    echo "🔑 Password:    ${DEFAULT_PASS}"
    echo "=========================================================="
    echo ""
}

# Strict Hotkey Helper for Y/N Prompts (Blocks spaces, backspaces, and invalid inputs)
get_strict_yn() {
    local prompt_msg=$1
    while true; do
        echo -n "$prompt_msg (y/n): "
        # -s hides input, -n1 reads exactly 1 character instantly
        read -s -n1 choice
        echo "$choice" # Echo the character back to screen for visibility
        
        case "$choice" in
            [yY]) return 0 ;;
            [nN]) return 1 ;;
            *) echo "[!] Invalid key. Strictly type 'y' or 'n' only." ;;
        esac
    done
}

# Function to display help menu
show_help() {
    echo "=========================================================="
    echo "🐳  Splunk4DFIR Environment Manager - Help Menu"
    echo "=========================================================="
    echo "Usage:"
    echo "  $0 --start         Launch the interactive menu to run/create Splunk instances"
    echo "  $0 --rm, --remove  Launch the deletion manager to permanently destroy instances"
    echo "  $0 --help          Display this guidance text"
    echo "=========================================================="
}

# Function to safely regenerate a clean Dockerfile with the limits applied
sanitize_dockerfile() {
    echo "[*] Regenerating clean Dockerfile with 100GB capacity & Dashboard Macro fix..."
     
    cat << EOF > Dockerfile
FROM splunk/splunk:9.2.1

USER root
RUN sudo microdnf -y --nodocs install jq git findutils  

# Pre-build app frameworks if needed
COPY --chown=splunk:splunk ./Splunk4DFIR /opt/splunk/etc/apps/Splunk4DFIR
RUN sudo git clone https://github.com/stoykovstoyk/splunk4dfir-dependencies.git /opt/splunk/etc/apps/Splunk4DFIR/bin/evtx2splunk || true
RUN sudo chown -R splunk:splunk /opt/splunk/etc/apps/Splunk4DFIR/bin/evtx2splunk
RUN sudo pip3 install -r /opt/splunk/etc/apps/Splunk4DFIR/bin/evtx2splunk/requirements.txt || true

# Pull static resources
RUN sudo curl -s https://raw.githubusercontent.com/stoykovstoyk/splunk4dfir-dependencies/refs/heads/main/dependencies/threathunting-keywords.csv -o /opt/splunk/etc/apps/Splunk4DFIR/lookups/threathunting-keywords.csv || true
RUN sudo curl -s https://raw.githubusercontent.com/stoykovstoyk/splunk4dfir-dependencies/refs/heads/main/dependencies/drivers.csv -o /opt/splunk/etc/apps/Splunk4DFIR/lookups/loldrivers.csv || true
RUN sudo curl -s https://raw.githubusercontent.com/stoykovstoyk/splunk4dfir-dependencies/refs/heads/main/dependencies/suspicious_http_user_agents_list.csv -o /opt/splunk/etc/apps/Splunk4DFIR/lookups/suspicious_http_user_agents_list.csv || true
RUN sudo chown -R splunk:splunk /opt/splunk/etc/apps/Splunk4DFIR/lookups/

# AUTOMATION FIX: Direct XML Modification
RUN find /opt/splunk/etc/apps/Splunk4DFIR/ -name "hayabusa.xml" -exec sed -i 's/\`hayabusa\`/index=*/g' {} + || true

# Apply configuration limits cleanly
RUN mkdir -p /opt/splunk/etc/system/local && printf '[settings]\nmax_upload_size = 102400\nsplunkdConnectionTimeout = 86400\nconnectionTimeout = 86400\n' > /opt/splunk/etc/system/local/web.conf
RUN printf '[any]\nmax_content_length = 107374182400\n' > /opt/splunk/etc/system/local/limits.conf

# Force Splunk to search all indexes (*) by default for the admin user
RUN mkdir -p /opt/splunk/etc/users/admin/user-prefs/local && \\
    printf '[general]\ndefault_earliest_time = -24h@h\ndefault_latest_time = now\nsearch_index = *\n' > /opt/splunk/etc/users/admin/user-prefs/local/user-prefs.conf

RUN chown -R splunk:splunk /opt/splunk/etc/system/local
RUN chown -R splunk:splunk /opt/splunk/etc/users/
EOF
}

# Function to build the image if it doesn't exist or needs update
build_image() {
    echo "[*] Building the Splunk4DFIR Docker image..."
    docker build -t splunk4dfir .
    if [ $? -ne 0 ]; then
        echo "[-] Docker build failed! Please check your Dockerfile manually."
        exit 1
    fi
}

# Function to ensure an EXISTING running container gets the limits applied
inject_limit_to_existing_container() {
    local container_name=$1
    echo "[*] Ensuring file paths, 100GB upload bypasses, and XML dashboard layouts are optimized..."
         
    docker exec -u root "$container_name" bash -c "
        mkdir -p /opt/splunk/etc/system/local
        printf '\n[settings]\nmax_upload_size = 102400\nsplunkdConnectionTimeout = 86400\nconnectionTimeout = 86400\n' > /opt/splunk/etc/system/local/web.conf
        printf '\n[any]\nmax_content_length = 107374182400\n' > /opt/splunk/etc/system/local/limits.conf
        
        mkdir -p /opt/splunk/etc/users/admin/user-prefs/local
        printf '[general]\ndefault_earliest_time = -24h@h\ndefault_latest_time = now\nsearch_index = *\n' > /opt/splunk/etc/users/admin/user-prefs/local/user-prefs.conf
        
        find /opt/splunk/etc/apps/Splunk4DFIR/ -name \"hayabusa.xml\" -exec sed -i 's/\`hayabusa\`/index=*/g' {} + 2>/dev/null
        
        chown -R splunk:splunk /opt/splunk/etc/system/local
        chown -R splunk:splunk /opt/splunk/etc/users/
        chown -R splunk:splunk /opt/splunk/etc/apps/Splunk4DFIR/
    " 2>/dev/null
}

# Helper function to clear anything using our static firewall ports
clear_port_conflicts() {
    echo "[*] Checking for port conflicts on web port $STATIC_WEB_PORT..."
    local conflicting_container=$(docker ps -q --filter "publish=$STATIC_WEB_PORT")
         
    if [ ! -z "$conflicting_container" ]; then
        local c_name=$(docker inspect --format='{{.Name}}' "$conflicting_container" | sed 's/\///')
        echo "[!] Container '$c_name' is currently using port $STATIC_WEB_PORT."
        
        if get_strict_yn "[?] Would you like to STOP it so the new container can use this firewall rule?"; then
            echo "[*] Stopping '$c_name'..."
            docker stop "$conflicting_container" > /dev/null
        else
            echo "[-] Aborted. Cannot bind multiple containers to port $STATIC_WEB_PORT simultaneously."
            exit 1
        fi
    fi
}

# Function to spin up a completely new container
create_new_container() {
    sanitize_dockerfile
    build_image

    read -p "Enter a name for your new container [Default: splunk4dfir]: " CONTAINER_NAME
    CONTAINER_NAME=${CONTAINER_NAME:-splunk4dfir}

    if [ $(docker ps -a -q -f name="^${CONTAINER_NAME}$") ]; then
        echo "[!] A container named '$CONTAINER_NAME' already exists."
        if get_strict_yn "[?] Force delete it and replace it?"; then
            docker rm -f "$CONTAINER_NAME"
        else
            echo "[-] Aborted to avoid overwriting '$CONTAINER_NAME'."
            exit 1
        fi
    fi

    clear_port_conflicts

    LOCAL_CONTAINER_DIR="./containers/$CONTAINER_NAME"
    echo "[*] Setting up storage environment inside ${LOCAL_CONTAINER_DIR}/artifacts..."
    mkdir -p "${LOCAL_CONTAINER_DIR}/artifacts"
    mkdir -p "./resources"   

    if [ ! -f "./resources/sankey-diagram-custom-visualization_130.tgz" ]; then
        echo "[*] Downloading missing Sankey Diagram components to local workspace..."
        curl -sL "https://github.com/stoykovstoyk/splunk4dfir-dependencies/blob/main/dependencies/splunk-sankey-diagram-custom-visualization_160.tgz" -o "./resources/sankey-diagram-custom-visualization_130.tgz" || true
    fi

    echo -n "Press any key when ready to launch the container..."
    read -s -n1

    echo ""
    echo "[*] Launching new container named '$CONTAINER_NAME' on IP $TARGET_IP..."
    docker run -d --name "$CONTAINER_NAME" \
    -e SPLUNK_START_ARGS="--accept-license --answer-yes --no-prompt" \
    -e SPLUNK_GENERAL_TERMS=--accept-sgt-current-at-splunk-com \
    -e SPLUNK_PASSWORD="$DEFAULT_PASS" \
    -e SPLUNK_APPS_URL="/mnt/resources/sankey-diagram-custom-visualization_130.tgz" \
    -p "$TARGET_IP":"$STATIC_WEB_PORT":8000 \
    -p "$TARGET_IP":"$STATIC_API_PORT":8089 \
    -v "$(pwd)/containers/$CONTAINER_NAME/artifacts:/mnt/artifacts" \
    -v "$(pwd)/resources:/mnt/resources" \
    splunk4dfir:latest

    echo "[*] Waiting for Splunk provisioning engine to initialize..."
    echo "[*] This takes roughly 2-3 minutes for a fresh lab instance. Please wait..."
     
    while true; do
        HEALTH_STATUS=$(docker inspect --format='{{.State.Health.Status}}' "$CONTAINER_NAME" 2>/dev/null)
        if [ "$HEALTH_STATUS" == "healthy" ]; then
            echo "[+] Container reached a completely healthy state!"
            break
        elif [ "$HEALTH_STATUS" == "unhealthy" ]; then
            echo "[-] Container startup reported unhealthy. Check logs via 'docker logs $CONTAINER_NAME'."
            exit 1
        fi
        sleep 5
    done

    inject_limit_to_existing_container "$CONTAINER_NAME"
    print_access_credentials "$TARGET_IP" "$STATIC_WEB_PORT"
}

# --- ARGUMENT ROUTING SYSTEM ---

if [ -z "$1" ]; then
    show_help
    exit 0
fi

MAPFILE=()
while IFS= read -r line; do
    MAPFILE+=("$line")
done < <(docker ps -a --filter "ancestor=splunk4dfir" --format "{{.Names}} (Status: {{.Status}})")

CONTAINER_COUNT=${#MAPFILE[@]}

case "$1" in
    "--rm"|"--remove")
        if [ $CONTAINER_COUNT -eq 0 ]; then
            echo "[-] No splunk4dfir containers found to delete."
            exit 0
        fi
        echo "=========================================================="
        echo "⚠  Splunk Container Deletion Manager"
        echo "=========================================================="
        for i in "${!MAPFILE[@]}"; do
            echo "$((i+1))) ${MAPFILE[$i]}"
        done
        echo "$((CONTAINER_COUNT+1))) Cancel and Exit"
        read -p "Choose an option (1-$((CONTAINER_COUNT+1))): " rm_choice
        if [[ "$rm_choice" -gt 0 && "$rm_choice" -le "$CONTAINER_COUNT" ]]; then
            TARGET_CONTAINER=$(echo "${MAPFILE[$((rm_choice-1))]}" | awk '{print $1}')
             
            if get_strict_yn "[?] Are you absolutely sure you want to permanently delete container '$TARGET_CONTAINER' and its host folder?"; then
                docker rm -f -v "$TARGET_CONTAINER" 2>/dev/null
                echo "[+] Successfully deleted container software layer for '$TARGET_CONTAINER'."
                 
                if [ -d "./containers/$TARGET_CONTAINER" ]; then
                    rm -rf "./containers/$TARGET_CONTAINER"
                    echo "[+] Automatically deleted host data directory: ./containers/$TARGET_CONTAINER"
                else
                    echo "[*] No host data directory found at ./containers/$TARGET_CONTAINER."
                fi
                echo "[+] Wiped clean."
            else
                echo "[-] Operation canceled."
            fi
        fi
        exit 0
        ;;

    "--start")
        if [ $CONTAINER_COUNT -eq 0 ]; then
            create_new_container
        else
            echo "=========================================================="
            echo "🐳  Splunk4DFIR Environment Manager"
            echo "=========================================================="
            for i in "${!MAPFILE[@]}"; do
                echo "$((i+1))) Start/Attach to: ${MAPFILE[$i]}"
            done
            echo "$((CONTAINER_COUNT+1))) Spin up a BRAND NEW independent container"
            read -p "What would you like to do? " choice

            if [[ "$choice" -gt 0 && "$choice" -le "$CONTAINER_COUNT" ]]; then
                TARGET_CONTAINER=$(echo "${MAPFILE[$((choice-1))]}" | awk '{print $1}')
                if [ $(docker ps -q -f name="^${TARGET_CONTAINER}$") ]; then
                    inject_limit_to_existing_container "$TARGET_CONTAINER"
                    echo "[+] Connected to active instance."
                    print_access_credentials "$TARGET_IP" "$STATIC_WEB_PORT"
                else
                    clear_port_conflicts
                    docker start "$TARGET_CONTAINER" > /dev/null
                    echo "[*] Waking up container, please wait for health initialization..."
                    while true; do
                        HEALTH_STATUS=$(docker inspect --format='{{.State.Health.Status}}' "$TARGET_CONTAINER" 2>/dev/null)
                        if [ "$HEALTH_STATUS" == "healthy" ] || [ -z "$HEALTH_STATUS" ]; then
                            break
                        fi
                        sleep 4
                    done
                    inject_limit_to_existing_container "$TARGET_CONTAINER"
                    echo "[+] Successfully attached and applied updates."
                    print_access_credentials "$TARGET_IP" "$STATIC_WEB_PORT"
                fi
            elif [ "$choice" -eq "$((CONTAINER_COUNT+1))" ]; then
                create_new_container
            fi
        fi
        ;;
    *)
        show_help
        exit 0
        ;;
esac
