#!/bin/bash

# Default Settings
PORT=""
SPEED="9600"
PARITY="none"

# Interface Colors
RED='\033[1;31m'
GREEN='\033[1;32m'
YELLOW='\033[1;33m'
BLUE='\033[1;34m'
CYAN='\033[1;36m'
NC='\033[0m'

# Root enforcement
if [ "$(id -u)" -ne 0 ]; then
  printf "${RED}ERROR: Please run this script with sudo!${NC}\n"
  exit 1
fi

# Dependency check
command -v mbpoll >/dev/null 2>&1 || (apt-get update && apt-get install -y mbpoll)
command -v python3 >/dev/null 2>&1 || (apt-get update && apt-get install -y python3 python3-serial)

# Trap Ctrl+C globally
trap 'printf "\n${YELLOW}>>> Cancelled. Returning to menu...${NC}\n"; sleep 1; continue' INT

detect_port() {
    PORT=$(ls /dev/ttyACM* /dev/ttyUSB* 2>/dev/null | head -n 1)
    if [ -z "$PORT" ]; then
        PORT="NOT FOUND"
    fi
}

detect_active_slave() {
    detect_port
    if [ "$PORT" = "NOT FOUND" ]; then
        echo "3 9600"
        return
    fi
    for baud in 9600 115200 19200; do
        for addr in 3 4 5 1 2 6 16; do
            if mbpoll -a $addr -b $baud -P $PARITY -m rtu -r 1 -c 1 -1 -t 4 -o 0.04 $PORT >/dev/null 2>&1; then
                echo "$addr $baud"
                return
            fi
        done
    done
    echo "3 9600"
}

scan_bus() {
    detect_port
    if [ "$PORT" = "NOT FOUND" ]; then
        printf "${RED}USB Converter not found! Check connections.${NC}\n"
        return
    fi
    
    FOUND=0
    for baud in 9600 115200 19200; do
        printf "${YELLOW}Scanning network via %s at %s bps...${NC}\n" "$PORT" "$baud"
        for addr in 1 2 3 4 5 6 11 12 13 16; do
            # Quick ping first
            if mbpoll -a $addr -b $baud -P $PARITY -m rtu -r 1 -c 1 -1 -t 4 -o 0.04 $PORT >/dev/null 2>&1; then
                printf "${GREEN}[+] Active Node Found -> ID: %s @ %s bps${NC} " "$addr" "$baud"
                FOUND=1
                
                # Dynamic payload parsing based on device types
                if [ "$addr" = "3" ] || [ "$addr" = "4" ] || [ "$addr" = "5" ]; then
                    # Parse Relay State (Coil 1)
                    R_STATE=$(mbpoll -a "$addr" -b "$baud" -P "$PARITY" -m rtu -t 0 -r 1 -c 1 -1 -t 2 "$PORT" 2>/dev/null | grep -E "^\[[0-9]+\]:" | awk '{print $2}')
                    if [ "$R_STATE" = "1" ]; then printf "[Type: Relay] -> ${GREEN}State: ON (Closed)${NC}\n"; else printf "[Type: Relay] -> ${RED}State: OFF (Open)${NC}\n"; fi
                
                elif [ "$addr" = "1" ] || [ "$addr" = "2" ] || [ "$addr" = "6" ]; then
                    # Parse VFD Output (Hz: Reg 16128, Amps: Reg 16138)
                    V_HZ=$(mbpoll -a "$addr" -b "$baud" -P "$PARITY" -m rtu -t 3 -r 16128 -c 1 -1 -t 2 "$PORT" 2>/dev/null | grep -E "^\[[0-9]+\]:" | awk '{print $2}')
                    V_AMP=$(mbpoll -a "$addr" -b "$baud" -P "$PARITY" -m rtu -t 3 -r 16138 -c 1 -1 -t 2 "$PORT" 2>/dev/null | grep -E "^\[[0-9]+\]:" | awk '{print $2}')
                    [ -z "$V_HZ" ] && V_HZ="0"
                    [ -z "$V_AMP" ] && V_AMP="0"
                    printf "[Type: VFD] -> ${CYAN}Freq: %s Hz, Current: %s A${NC}\n" "$V_HZ" "$V_AMP"
                
                elif [ "$addr" = "16" ]; then
                    # Parse Pressure Sensor Module (Reg 288)
                    P_VAL=$(mbpoll -a "$addr" -b "$baud" -P "$PARITY" -m rtu -t 3 -r 288 -c 1 -1 -t 2 "$PORT" 2>/dev/null | grep -E "^\[[0-9]+\]:" | awk '{print $2}')
                    [ -z "$P_VAL" ] && P_VAL="0"
                    printf "[Type: Sensor Module] -> ${YELLOW}Main Pipe Pressure: %s Bar${NC}\n" "$P_VAL"
                else
                    printf "[Type: Unknown Modbus Device]\n"
                fi
            fi
        done
    done
    if [ "$FOUND" -eq 0 ]; then
        printf "${RED}No active nodes found on the bus.${NC}\n"
    fi
}

clear

while true; do
    detect_port
    clear
    printf "${BLUE}==================================================${NC}\n"
    printf "${CYAN}     DYNAMIC RS-485 MULTI-BAUD ENGINE             ${NC}\n"
    printf "${BLUE}==================================================${NC}\n"
    if [ "$PORT" = "NOT FOUND" ]; then
        printf "${YELLOW}Port:${NC} ${RED}%s${NC}   ${YELLOW}Global Baudrate:${NC} %s\n" "$PORT" "$SPEED"
    else
        printf "${YELLOW}Port:${NC} ${GREEN}%s${NC}   ${YELLOW}Global Baudrate:${NC} %s\n" "$PORT" "$SPEED"
    fi
    printf "${BLUE}--------------------------------------------------${NC}\n"
    printf " ${GREEN}1)${NC} Scan Network (Dynamic Multi-Baud Auto-Discovery)\n"
    printf " ${GREEN}2)${NC} Manually Change Baudrate (Current: %s)\n" "$SPEED"
    printf " ${GREEN}3)${NC} DYNAMIC READ REGISTER (Auto-locks Speed & ID)\n"
    printf " ${GREEN}4)${NC} DYNAMIC WRITE REGISTER (Direct payload injection)\n"
    printf " ${RED}5)${NC} BROADCAST FORCE SLAVE ID (Via Address 0)\n"
    printf " ${RED}6) Exit${NC}\n"
    printf "${BLUE}==================================================${NC}\n"
    printf "Option [1-6]: "
    read choice

    case "$choice" in
        1)
            printf "\n"
            scan_bus
            ;;
        2)
            printf "\nAvailable speeds: 1) 9600  2) 19200  3) 115200\nNumber: "
            read sp_ch
            case "$sp_ch" in
                1) SPEED="9600" ;;
                2) SPEED="19200" ;;
                3) SPEED="115200" ;;
            esac
            ;;
        3)
            detect_port
            if [ "$PORT" = "NOT FOUND" ]; then
                printf "\n${RED}ERROR: Adapter disconnected!${NC}\n"
                sleep 1; continue
            fi

            printf "\n${CYAN}--- DYNAMIC READ INTERFACE ---${NC}\n"
            printf "${CYAN}Probing network for active hardware and baudrates...${NC}\n"
            
            PROBE_RES=$(detect_active_slave)
            SUGGESTED_ID=$(echo "$PROBE_RES" | awk '{print $1}')
            SUGGESTED_BAUD=$(echo "$PROBE_RES" | awk '{print $2}')
            
            SPEED="$SUGGESTED_BAUD"
            printf "${GREEN}[Auto-Aligned Node Speed: %s bps]${NC}\n" "$SPEED"

            printf "Target Slave ID [Auto-Detected: %s]: " "$SUGGESTED_ID"
            read dyn_id
            [ -z "$dyn_id" ] && dyn_id="$SUGGESTED_ID"

            DEFAULT_TYPE="3"
            DEFAULT_REG="1"
            if [ "$dyn_id" = "3" ] || [ "$dyn_id" = "4" ] || [ "$dyn_id" = "5" ]; then DEFAULT_TYPE="0"; fi
            if [ "$dyn_id" = "1" ] || [ "$dyn_id" = "2" ] || [ "$dyn_id" = "6" ]; then DEFAULT_REG="16128"; fi
            if [ "$dyn_id" = "16" ]; then DEFAULT_REG="288"; fi

            printf "Register Type [0-Coil, 3-Holding] [Default: %s]: " "$DEFAULT_TYPE"
            read dyn_type
            [ -z "$dyn_type" ] && dyn_type="$DEFAULT_TYPE"

            printf "Register Address (Dec) [Default: %s]: " "$DEFAULT_REG"
            read dyn_reg
            [ -z "$dyn_reg" ] && dyn_reg="$DEFAULT_REG"

            printf "Count [Default: 1]: "
            read dyn_count
            [ -z "$dyn_count" ] && dyn_count="1"
            
            printf "\n${YELLOW}>>> Querying Modbus Bus at %s bps...${NC}\n" "$SPEED"
            RAW_OUT=$(mbpoll -a "$dyn_id" -b "$SPEED" -P "$PARITY" -m rtu -t "$dyn_type" -r "$dyn_reg" -c "$dyn_count" -1 -t 4 "$PORT" 2>&1)
            
            if echo "$RAW_OUT" | grep -q "failed"; then
                printf "${RED}ERROR: Connection timed out or illegal function!${NC}\n"
            else
                printf "${GREEN}=== PARSED MODBUS LIVE DATA ===${NC}\n"
                echo "$RAW_OUT" | grep -E "^\[[0-9]+\]:" | while read -r line; do
                    REG_NUM=$(echo "$line" | awk -F'[][]' '{print $2}')
                    REG_VAL=$(echo "$line" | awk '{print $2}')
                    printf " ${CYAN}[Device ID: %s]${NC} -> Register [Type %s, Addr %s] -> ${GREEN}Value: %s${NC}\n" "$dyn_id" "$dyn_type" "$REG_NUM" "$REG_VAL"
                done
            fi
            ;;
        4)
            detect_port
            if [ "$PORT" = "NOT FOUND" ]; then
                printf "\n${RED}ERROR: Adapter disconnected!${NC}\n"
                sleep 1; continue
            fi

            printf "\n${CYAN}--- DYNAMIC WRITE INTERFACE ---${NC}\n"
            printf "${CYAN}Probing network for active hardware and baudrates...${NC}\n"
            PROBE_RES=$(detect_active_slave)
            SUGGESTED_ID=$(echo "$PROBE_RES" | awk '{print $1}')
            SUGGESTED_BAUD=$(echo "$PROBE_RES" | awk '{print $2}')
            
            SPEED="$SUGGESTED_BAUD"
            printf "${GREEN}[Auto-Aligned Node Speed: %s bps]${NC}\n" "$SPEED"

            printf "Target Slave ID [Auto-Detected: %s]: " "$SUGGESTED_ID"
            read dyn_id
            [ -z "$dyn_id" ] && dyn_id="$SUGGESTED_ID"

            DEFAULT_TYPE="0"
            DEFAULT_REG="1"
            if [ "$dyn_id" = "1" ] || [ "$dyn_id" = "2" ] || [ "$dyn_id" = "6" ] || [ "$dyn_id" = "16" ]; then DEFAULT_TYPE="3"; fi

            printf "Write Type [0-Coil, 3-Holding] [Default: %s]: " "$DEFAULT_TYPE"
            read dyn_type
            [ -z "$dyn_type" ] && dyn_type="$DEFAULT_TYPE"

            printf "Register Address (Dec) [Default: %s]: " "$DEFAULT_REG"
            read dyn_reg
            [ -z "$dyn_reg" ] && dyn_reg="$DEFAULT_REG"

            printf "Value to write (Dec) [Default: 1]: "
            read dyn_val
            [ -z "$dyn_val" ] && dyn_val="1"
            
            printf "\n${YELLOW}>>> Injecting value %s at %s bps...${NC}\n" "$dyn_val" "$SPEED"
            if mbpoll -a "$dyn_id" -b "$SPEED" -P "$PARITY" -m rtu -t "$dyn_type" -r "$dyn_reg" -1 "$PORT" "$dyn_val" >/dev/null 2>&1; then
                printf "${GREEN}[Success] Data successfully written to ID %s!${NC}\n" "$dyn_id"
            else
                printf "${RED}[Failed] Write timeout. No device answered.${NC}\n"
            fi
            ;;
        5)
            detect_port
            if [ "$PORT" = "NOT FOUND" ]; then
                printf "\n${RED}ERROR: Adapter disconnected!${NC}\n"
                sleep 1; continue
            fi

            printf "\n${RED}=== HARDCORE BROADCAST ID OVERWRITE ===${NC}\n"
            printf "Enter New Target ID (1-247) [Default: 4]: "
            read new_id
            [ -z "$new_id" ] && new_id="4"

            printf "${CYAN}>>> Injecting raw Python broadcast packet to Address 0...${NC}\n"
            python3 -c "
import serial, struct
def crc16(data):
    crc = 0xFFFF
    for pos in data:
        crc ^= pos
        for _ in range(8):
            if (crc & 1) != 0:
                crc >>= 1
                crc ^= 0xA001
            else:
                crc >>= 1
    return crc
msg = struct.pack('>BBHH', 0, 6, 255, int($new_id))
msg += struct.pack('<H', crc16(msg))
with serial.Serial('$PORT', $SPEED, timeout=1) as ser:
    ser.write(msg)
"
            printf "\n${RED}⚠️ Cycle device power now! (Unplug for 5 sec)${NC}\n"
            printf "Once re-powered, press [Enter] to verify..."
            read block
            
            printf "\n${YELLOW}>>> Verifying new node address...${NC}\n"
            mbpoll -a "$new_id" -b "$SPEED" -P "$PARITY" -m rtu -t 0 -r 1 -c 1 -1 -t 2 "$PORT"
            ;;
        6)
            trap - INT
            break
            ;;
    esac
    printf "\n"
    printf "Press [Enter] to return to menu..."
    read temp
done
