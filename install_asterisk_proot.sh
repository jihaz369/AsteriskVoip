#!/bin/bash
# =============================================================================
# Asterisk Installer & Configurator for proot-distro Ubuntu
# =============================================================================
# This script installs Asterisk on a proot-distro Ubuntu environment,
# detects whether Asterisk uses pjsip.conf or sip.conf, and generates
# custom configuration files based on user input.
#
# Usage: bash install_asterisk_proot.sh
# =============================================================================

set -e

# Colors for output
RED='\033[0;31m'
GREEN='\033[0;32m'
YELLOW='\033[1;33m'
BLUE='\033[0;34m'
CYAN='\033[0;36m'
NC='\033[0m' # No Color

# =============================================================================
# Helper Functions
# =============================================================================

print_banner() {
    echo -e "${CYAN}"
    echo "╔══════════════════════════════════════════════════════════════════════╗"
    echo "║           Asterisk PBX Installer for proot-distro Ubuntu           ║"
    echo "║         PJSIP Configuration | Voicemail | Extensions               ║"
    echo "╚══════════════════════════════════════════════════════════════════════╝"
    echo -e "${NC}"
}

info() {
    echo -e "${BLUE}[INFO]${NC} $1"
}

success() {
    echo -e "${GREEN}[OK]${NC} $1"
}

warn() {
    echo -e "${YELLOW}[WARN]${NC} $1"
}

error() {
    echo -e "${RED}[ERROR]${NC} $1"
}

ask_yes_no() {
    local prompt="$1"
    local default="${2:-y}"
    while true; do
        if [[ "$default" == "y" ]]; then
            read -rp "${prompt} [Y/n]: " response
            response=${response:-y}
        else
            read -rp "${prompt} [y/N]: " response
            response=${response:-n}
        fi
        case "$response" in
            [Yy]* ) return 0;;
            [Nn]* ) return 1;;
            * ) echo "Please answer yes or no.";;
        esac
    done
}

ask_number() {
    local prompt="$1"
    local min="${2:-1}"
    local max="${3:-100}"
    while true; do
        read -rp "${prompt} [${min}-${max}]: " num
        if [[ "$num" =~ ^[0-9]+$ ]] && (( num >= min && num <= max )); then
            echo "$num"
            return 0
        fi
        echo "Please enter a valid number between ${min} and ${max}."
    done
}

ask_string() {
    local prompt="$1"
    local default="$2"
    if [[ -n "$default" ]]; then
        read -rp "${prompt} [${default}]: " str
        echo "${str:-$default}"
    else
        read -rp "${prompt}: " str
        echo "$str"
    fi
}

# =============================================================================
# Check Environment
# =============================================================================

check_environment() {
    info "Checking environment..."

    # Check if running in proot-distro
    if [[ -n "$PROOT_DISTRO" ]] || [[ -d /data/data/com.termux/files/usr ]]; then
        success "Detected proot-distro environment"
    else
        warn "Not in proot-distro. This script is designed for proot-distro Ubuntu."
        if ! ask_yes_no "Continue anyway?" "n"; then
            exit 1
        fi
    fi

    # Check Ubuntu
    if [[ -f /etc/os-release ]]; then
        source /etc/os-release
        if [[ "$ID" == "ubuntu" ]] || [[ "$ID_LIKE" == *"ubuntu"* ]]; then
            success "Detected Ubuntu: $PRETTY_NAME"
        else
            warn "OS appears to be $PRETTY_NAME, not Ubuntu."
            if ! ask_yes_no "Continue anyway?" "n"; then
                exit 1
            fi
        fi
    fi

    # Check for root/sudo
    if [[ "$EUID" -ne 0 ]]; then
        if command -v sudo &>/dev/null; then
            SUDO="sudo"
            info "Will use sudo for privileged operations"
        else
            error "Root or sudo access required. Please run as root or install sudo."
            exit 1
        fi
    else
        SUDO=""
    fi
}

# =============================================================================
# Update System & Install Dependencies
# =============================================================================

install_dependencies() {
    info "Installing Asterisk and dependencies..."
    # Update package lists first
    $SUDO apt-get update -y || {
        error "Failed to update package lists. Check your internet connection."
        exit 1
    }

    # Install core Asterisk packages (asterisk-voicemail merged into asterisk-modules in Ubuntu 26.04+)
    $SUDO apt-get install -y --no-install-recommends \
        asterisk \
        asterisk-modules \
        asterisk-config \
        asterisk-core-sounds-en \
        asterisk-core-sounds-en-gsm \
        sox \
        libncurses-dev \
        libjansson-dev \
        libxml2-dev \
        libsqlite3-dev \
        uuid-dev \
        libssl-dev \
        libedit-dev \
        libsrtp2-dev \
        libspandsp-dev \
        libcurl4-openssl-dev \
        libopus-dev \
        libnewt-dev \
        git \
        wget \
        curl \
        || true

    # Verify voicemail app is available (may be in asterisk-modules or asterisk core)
    if ! dpkg -L asterisk-modules 2>/dev/null | grep -q app_voicemail; then
        warn "app_voicemail not found in asterisk-modules, checking asterisk core..."
        if ! dpkg -L asterisk 2>/dev/null | grep -q app_voicemail; then
            warn "Voicemail module may not be installed. Voicemail features might be limited."
        fi
    fi

    # Verify Asterisk was installed successfully
    if ! command -v asterisk &>/dev/null; then
        error "Asterisk installation failed. The 'asterisk' command was not found."
        error "Possible causes:"
        error "  - Package not available for this architecture (arm64)"
        error "  - Repository issues"
        error "  - Disk space full"
        exit 1
    fi

    # Show installed version
    local ast_version
    ast_version=$(asterisk -V 2>/dev/null | head -1 || echo "unknown")
    success "Asterisk installed: $ast_version"
}

# =============================================================================
# Detect SIP Configuration Type
# =============================================================================

detect_sip_config() {
    info "Detecting Asterisk SIP configuration type..."

    local conf_dir="/etc/asterisk"

    # Check if pjsip.conf exists (modern Asterisk)
    if [[ -f "$conf_dir/pjsip.conf" ]]; then
        USE_PJSIP=true
        success "PJSIP configuration detected (pjsip.conf exists)"
    elif [[ -f "$conf_dir/sip.conf" ]]; then
        # Check if chan_pjsip is loaded
        if $SUDO asterisk -rx "module show like pjsip" 2>/dev/null | grep -q "res_pjsip"; then
            USE_PJSIP=true
            success "PJSIP module loaded, using pjsip.conf"
        else
            USE_PJSIP=false
            success "Legacy chan_sip detected, using sip.conf"
        fi
    else
        # Default to PJSIP for modern Asterisk (19+)
        local version
        version=$($SUDO asterisk -V 2>/dev/null | grep -oP '\d+' | head -1)
        if [[ -n "$version" ]] && (( version >= 19 )); then
            USE_PJSIP=true
            success "Asterisk version ${version} >= 19, defaulting to PJSIP"
        else
            USE_PJSIP=true
            success "Defaulting to PJSIP (modern standard)"
        fi
    fi

    if [[ "$USE_PJSIP" == true ]]; then
        info "Configuration mode: PJSIP (pjsip.conf)"
    else
        info "Configuration mode: Legacy SIP (sip.conf)"
    fi
}

# =============================================================================
# Collect User Input for Nodes
# =============================================================================

collect_node_info() {
    echo -e "\n${CYAN}══════════════════════════════════════════════════════════════════════${NC}"
    echo -e "${CYAN}                    Node Configuration${NC}"
    echo -e "${CYAN}══════════════════════════════════════════════════════════════════════${NC}\n"

    NUM_NODES=$(ask_number "How many SIP nodes (extensions) do you want to configure?" 1 50)

    declare -g -a NODE_NUMBERS
    declare -g -a NODE_NAMES
    declare -g -a NODE_PASSWORDS
    declare -g -a NODE_VM_PASSWORDS

    for ((i=1; i<=NUM_NODES; i++)); do
        echo -e "\n${YELLOW}--- Node $i of $NUM_NODES ---${NC}"

        local default_ext=$((1000 + i))
        local ext
        ext=$(ask_number "Extension number for node $i" 1000 9999)
        NODE_NUMBERS[$i]="$ext"

        local name
        name=$(ask_string "Display name for extension $ext" "User $ext")
        NODE_NAMES[$i]="$name"

        local pass
        pass=$(ask_string "SIP password for extension $ext" "secret${ext}")
        NODE_PASSWORDS[$i]="$pass"

        local vm_pass
        vm_pass=$(ask_string "Voicemail PIN for extension $ext" "${ext}")
        NODE_VM_PASSWORDS[$i]="$vm_pass"

        success "Node $i configured: Extension $ext (${name})"
    done

    echo -e "\n${GREEN}✓ All $NUM_NODES nodes configured${NC}\n"
}

# =============================================================================
# Backup Original Configs
# =============================================================================

backup_configs() {
    local conf_dir="/etc/asterisk"
    local backup_dir="$conf_dir/backups/$(date +%Y%m%d_%H%M%S)"

    info "Creating backup directory: $backup_dir"
    $SUDO mkdir -p "$backup_dir"

    # Backup existing files
    for file in pjsip.conf sip.conf extensions.conf voicemail.conf; do
        if [[ -f "$conf_dir/$file" ]]; then
            $SUDO cp "$conf_dir/$file" "$backup_dir/"
            success "Backed up $file"
        fi
    done

    # Backup modules.conf to ensure PJSIP is loaded
    if [[ -f "$conf_dir/modules.conf" ]]; then
        $SUDO cp "$conf_dir/modules.conf" "$backup_dir/"
    fi

    success "Backups saved to $backup_dir"
}

# =============================================================================
# Generate PJSIP Configuration
# =============================================================================

generate_pjsip_conf() {
    local conf_file="/etc/asterisk/pjsip.conf"

    info "Generating pjsip.conf..."

    cat << 'EOF' | $SUDO tee "$conf_file" > /dev/null
; =============================================================================
; PJSIP Configuration - Auto-generated by Asterisk Installer
; =============================================================================
; Transport definitions
[transport-udp]
type=transport
protocol=udp
bind=0.0.0.0:5060
; Uncomment for TCP support
;[transport-tcp]
;type=transport
;protocol=tcp
;bind=0.0.0.0:5060
; Uncomment for TLS support
;[transport-tls]
;type=transport
;protocol=tls
;bind=0.0.0.0:5061
cert_file=/etc/asterisk/keys/asterisk.pem
priv_key_file=/etc/asterisk/keys/asterisk.pem
; =============================================================================
; Endpoint Template
; =============================================================================
[endpoint-template](!)
type=endpoint
transport=transport-udp
context=from-internal
disallow=all
allow=ulaw
allow=alaw
allow=opus
dtmf_mode=rfc4733
direct_media=no
send_rpid=yes
send_pai=yes
; NAT settings (adjust if behind NAT)
;rtp_symmetric=yes
;force_rport=yes
;rewrite_contact=yes
; =============================================================================
; Auth Template
; =============================================================================
[auth-template](!)
type=auth
auth_type=userpass
; =============================================================================
; AOR Template
; =============================================================================
[aor-template](!)
type=aor
max_contacts=5
remove_existing=yes
default_expiration=120
minimum_expiration=60
maximum_expiration=3600
qualify_frequency=60
; =============================================================================
; Identify Template
; =============================================================================
[identify-template](!)
type=identify
EOF

    # Generate nodes
    for ((i=1; i<=NUM_NODES; i++)); do
        local ext="${NODE_NUMBERS[$i]}"
        local name="${NODE_NAMES[$i]}"
        local pass="${NODE_PASSWORDS[$i]}"

        cat << EOF | $SUDO tee -a "$conf_file" > /dev/null

; ---------------------------------------------------------------------------
; Extension ${ext} - ${name}
; ---------------------------------------------------------------------------
[${ext}](endpoint-template)
auth=auth-${ext}
aors=aor-${ext}
callerid="${name}" <${ext}>
mailboxes=${ext}@default

[auth-${ext}](auth-template)
username=${ext}
password=${pass}

[aor-${ext}](aor-template)
contact=sip:${ext}@localhost:5060

[identify-${ext}](identify-template)
endpoint=${ext}
;match=192.168.1.0/24  ; Uncomment and adjust for specific subnet
EOF
    done

    $SUDO chown asterisk:asterisk "$conf_file"
    $SUDO chmod 640 "$conf_file"
    success "pjsip.conf generated with $NUM_NODES endpoints"
}

# =============================================================================
# Generate Legacy SIP Configuration (Fallback)
# =============================================================================

generate_sip_conf() {
    local conf_file="/etc/asterisk/sip.conf"

    info "Generating sip.conf (legacy mode)..."

    cat << 'EOF' | $SUDO tee "$conf_file" > /dev/null
; =============================================================================
; SIP Configuration (Legacy chan_sip) - Auto-generated
; =============================================================================
[general]
context=default
allowguest=no
udpbindaddr=0.0.0.0
tcpenable=no
srvlookup=yes
nat=no
language=en
relaxdtmf=yes
rtptimeout=60
rtpholdtimeout=300
disallow=all
allow=ulaw
allow=alaw
allow=opus
; NAT settings (uncomment if behind NAT)
;externip=YOUR_PUBLIC_IP
;localnet=192.168.0.0/255.255.0.0
; =============================================================================
; Peer Template
; =============================================================================
[peer-template](!)
type=friend
host=dynamic
context=from-internal
dtmfmode=rfc4733
sendrpid=yes
trustrpid=yes
nat=no
directmedia=no
canreinvite=no
EOF

    # Generate nodes
    for ((i=1; i<=NUM_NODES; i++)); do
        local ext="${NODE_NUMBERS[$i]}"
        local name="${NODE_NAMES[$i]}"
        local pass="${NODE_PASSWORDS[$i]}"

        cat << EOF | $SUDO tee -a "$conf_file" > /dev/null

; ---------------------------------------------------------------------------
; Extension ${ext} - ${name}
; ---------------------------------------------------------------------------
[${ext}](peer-template)
secret=${pass}
callerid="${name}" <${ext}>
mailbox=${ext}@default
EOF
    done

    $SUDO chown asterisk:asterisk "$conf_file"
    $SUDO chmod 640 "$conf_file"
    success "sip.conf generated with $NUM_NODES peers"
}

# =============================================================================
# Generate Extensions Configuration
# =============================================================================

generate_extensions_conf() {
    local conf_file="/etc/asterisk/extensions.conf"

    info "Generating extensions.conf..."

    cat << 'EOF' | $SUDO tee "$conf_file" > /dev/null
; =============================================================================
; Dialplan Configuration - Auto-generated by Asterisk Installer
; =============================================================================
[general]
static=yes
writeprotect=no
clearglobalvars=no

[globals]
RING_TIME=30
VM_TIMEOUT=15
; =============================================================================
; Internal Context - Extension-to-Extension Calls
; =============================================================================
[from-internal]
; Echo test
exten => 600,1,NoOp(Echo Test)
 same => n,Answer()
 same => n,Playback(demo-echotest)
 same => n,Echo()
 same => n,Playback(demo-echodone)
 same => n,Hangup()

; Voicemail access
exten => *97,1,NoOp(Voicemail Main)
 same => n,Answer()
 same => n,VoiceMailMain(${CALLERID(num)}@default,s)
 same => n,Hangup()

; Check voicemail from another extension
exten => *98,1,NoOp(Voicemail Main - Other Mailbox)
 same => n,Answer()
 same => n,VoiceMailMain(@default)
 same => n,Hangup()

; Conference room
exten => 800,1,NoOp(Conference Room)
 same => n,Answer()
 same => n,ConfBridge(1)
 same => n,Hangup()

; Music on hold test
exten => 601,1,NoOp(Music on Hold Test)
 same => n,Answer()
 same => n,MusicOnHold()
 same => n,Hangup()
EOF

    # Generate extension dial rules
    for ((i=1; i<=NUM_NODES; i++)); do
        local ext="${NODE_NUMBERS[$i]}"
        local name="${NODE_NAMES[$i]}"

        if [[ "$USE_PJSIP" == true ]]; then
            cat << EOF | $SUDO tee -a "$conf_file" > /dev/null

; Extension ${ext} - ${name}
exten => ${ext},1,NoOp(Call to ${name} at extension ${ext})
 same => n,Dial(PJSIP/${ext},\${RING_TIME},tT)
 same => n,GotoIf($[\${DIALSTATUS}=BUSY]?busy)
 same => n,GotoIf($[\${DIALSTATUS}=NOANSWER]?noanswer)
 same => n,GotoIf($[\${DIALSTATUS}=UNAVAILABLE]?unavailable)
 same => n,Hangup()
 same => n(busy),VoiceMail(${ext}@default,b)
 same => n,Hangup()
 same => n(noanswer),VoiceMail(${ext}@default,u)
 same => n,Hangup()
 same => n(unavailable),VoiceMail(${ext}@default,u)
 same => n,Hangup()
EOF
        else
            cat << EOF | $SUDO tee -a "$conf_file" > /dev/null

; Extension ${ext} - ${name}
exten => ${ext},1,NoOp(Call to ${name} at extension ${ext})
 same => n,Dial(SIP/${ext},\${RING_TIME},tT)
 same => n,GotoIf($[\${DIALSTATUS}=BUSY]?busy)
 same => n,GotoIf($[\${DIALSTATUS}=NOANSWER]?noanswer)
 same => n,GotoIf($[\${DIALSTATUS}=UNAVAILABLE]?unavailable)
 same => n,Hangup()
 same => n(busy),VoiceMail(${ext}@default,b)
 same => n,Hangup()
 same => n(noanswer),VoiceMail(${ext}@default,u)
 same => n,Hangup()
 same => n(unavailable),VoiceMail(${ext}@default,u)
 same => n,Hangup()
EOF
        fi
    done

    # Add invalid and timeout handlers
    cat << 'EOF' | $SUDO tee -a "$conf_file" > /dev/null

; Handle invalid extensions
exten => i,1,NoOp(Invalid extension dialed)
 same => n,Playback(pbx-invalid)
 same => n,Hangup()

; Handle timeouts
exten => t,1,NoOp(Timeout)
 same => n,Playback(vm-goodbye)
 same => n,Hangup()

; =============================================================================
; Incoming Context (for external calls/trunks)
; =============================================================================
[incoming]
; Default incoming handler - route to auto-attendant or ring group
exten => s,1,NoOp(Incoming call)
 same => n,Answer()
 same => n,Playback(enter-ext-of-person)
 same => n,WaitExten(10)
 same => n,Hangup()

; =============================================================================
; Default Context (minimal)
; =============================================================================
[default]
exten => s,1,NoOp(Default context)
 same => n,Answer()
 same => n,Playback(hello-world)
 same => n,Hangup()
EOF

    $SUDO chown asterisk:asterisk "$conf_file"
    $SUDO chmod 640 "$conf_file"
    success "extensions.conf generated with dialplan for $NUM_NODES extensions"
}

# =============================================================================
# Generate Voicemail Configuration
# =============================================================================

generate_voicemail_conf() {
    local conf_file="/etc/asterisk/voicemail.conf"

    info "Generating voicemail.conf..."

    cat << 'EOF' | $SUDO tee "$conf_file" > /dev/null
; =============================================================================
; Voicemail Configuration - Auto-generated by Asterisk Installer
; =============================================================================
[general]
; Format for voicemail files
format=wav49|gsm|wav
; Attach voicemail to email (requires email server config)
;attach=yes
; Maximum message length in seconds
maxmsg=100
; Maximum message length per voicemail
maxsecs=300
; Minimum message length
minsecs=3
; Maximum greeting length
maxgreet=60
; Operator exit key
operator=yes
; Review message before saving
review=yes
; Say CID
saycid=yes
; Say envelope (date/time)
envelope=yes
; Allow dialout from voicemail
;dialout=from-internal
; Allow callback from voicemail
;callback=from-internal
; Exit context
;exitcontext=from-internal
; =============================================================================
; Email settings (configure if you have a mail server)
; =============================================================================
;serveremail=asterisk@localhost
;fromstring=Asterisk PBX
;emailsubject=[PBX] New voicemail \${VM_MSGNUM} in mailbox \${VM_MAILBOX}
;emailbody=Dear \${VM_NAME}:\n\nYou have a new voicemail \${VM_DUR} long in mailbox \${VM_MAILBOX}\nfrom \${VM_CIDNAME} <\${VM_CIDNUM}> on \${VM_DATE}.\n\n--Asterisk PBX\n
; =============================================================================
; Context: default
; =============================================================================
[default]
EOF

    # Generate voicemail boxes
    for ((i=1; i<=NUM_NODES; i++)); do
        local ext="${NODE_NUMBERS[$i]}"
        local name="${NODE_NAMES[$i]}"
        local vm_pass="${NODE_VM_PASSWORDS[$i]}"

        cat << EOF | $SUDO tee -a "$conf_file" > /dev/null
; Extension ${ext} - ${name}
${ext} => ${vm_pass},${name},${ext}@localhost
EOF
    done

    $SUDO chown asterisk:asterisk "$conf_file"
    $SUDO chmod 640 "$conf_file"
    success "voicemail.conf generated with $NUM_NODES mailboxes"
}

# =============================================================================
# Ensure PJSIP Module is Loaded
# =============================================================================

ensure_pjsip_loaded() {
    if [[ "$USE_PJSIP" != true ]]; then
        return 0
    fi

    local modules_conf="/etc/asterisk/modules.conf"

    info "Ensuring PJSIP modules are loaded..."

    # Check if modules.conf has noload for pjsip
    if [[ -f "$modules_conf" ]]; then
        if grep -q "noload.*res_pjsip" "$modules_conf" 2>/dev/null; then
            warn "Found noload for PJSIP modules in modules.conf"
            info "Removing noload entries for PJSIP modules..."
            $SUDO sed -i '/noload.*res_pjsip/d' "$modules_conf"
        fi
    fi

    # Ensure modules.conf exists with autoload
    if [[ ! -f "$modules_conf" ]]; then
        cat << 'EOF' | $SUDO tee "$modules_conf" > /dev/null
[modules]
autoload=yes
; Explicitly load PJSIP modules
load => res_pjsip.so
load => res_pjsip_endpoint_identifier_ip.so
load => res_pjsip_outbound_registration.so
load => res_pjsip_sdp_rtp.so
load => res_pjsip_t38.so
load => res_pjsip_transport_websocket.so
load => res_pjsip_xpidf_body_generator.so
load => res_pjsip_pidf_body_generator.so
load => res_pjsip_dialog_info_body_generator.so
load => res_pjsip_mwi.so
load => res_pjsip_notify.so
load => res_pjsip_pubsub.so
load => res_pjsip_messaging.so
load => chan_pjsip.so
EOF
        $SUDO chown asterisk:asterisk "$modules_conf"
        $SUDO chmod 640 "$modules_conf"
    fi

    success "PJSIP module configuration verified"
}

# =============================================================================
# Set Permissions
# =============================================================================

set_permissions() {
    info "Setting Asterisk file permissions..."

    # Ensure asterisk user exists
    if ! id -u asterisk &>/dev/null; then
        $SUDO groupadd -f asterisk
        $SUDO useradd -r -d /var/lib/asterisk -g asterisk -s /bin/false asterisk 2>/dev/null || true
        $SUDO usermod -aG audio,dialout asterisk 2>/dev/null || true
    fi

    # Set ownership
    $SUDO chown -R asterisk:asterisk /etc/asterisk 2>/dev/null || true
    $SUDO chown -R asterisk:asterisk /var/lib/asterisk 2>/dev/null || true
    $SUDO chown -R asterisk:asterisk /var/log/asterisk 2>/dev/null || true
    $SUDO chown -R asterisk:asterisk /var/spool/asterisk 2>/dev/null || true

    # Fix permissions
    $SUDO chmod -R 640 /etc/asterisk/*.conf 2>/dev/null || true
    $SUDO chmod 750 /etc/asterisk 2>/dev/null || true

    success "Permissions set"
}

# =============================================================================
# Start Asterisk
# =============================================================================

start_asterisk() {
    info "Starting Asterisk..."

    # Try systemd first
    if command -v systemctl &>/dev/null; then
        $SUDO systemctl enable asterisk 2>/dev/null || true
        $SUDO systemctl restart asterisk 2>/dev/null || true
        sleep 2
        if $SUDO systemctl is-active asterisk &>/dev/null; then
            success "Asterisk started via systemd"
            return 0
        fi
    fi

    # Fallback to direct start
    if command -v asterisk &>/dev/null; then
        $SUDO asterisk -g 2>/dev/null || true
        sleep 2
        if pgrep -x "asterisk" > /dev/null; then
            success "Asterisk started directly"
            return 0
        fi
    fi

    warn "Could not start Asterisk automatically. You may need to start it manually."
    return 1
}

# =============================================================================
# Reload Configuration
# =============================================================================

reload_config() {
    info "Reloading Asterisk configuration..."

    if pgrep -x "asterisk" > /dev/null; then
        if [[ "$USE_PJSIP" == true ]]; then
            $SUDO asterisk -rx "pjsip reload" 2>/dev/null || warn "PJSIP reload failed"
        else
            $SUDO asterisk -rx "module reload chan_sip.so" 2>/dev/null || warn "chan_sip reload failed"
        fi

        $SUDO asterisk -rx "dialplan reload" 2>/dev/null || warn "Dialplan reload failed"
        $SUDO asterisk -rx "voicemail reload" 2>/dev/null || warn "Voicemail reload failed"
        $SUDO asterisk -rx "core reload" 2>/dev/null || true

        success "Configuration reloaded"
    else
        warn "Asterisk not running. Configuration will be loaded on next start."
    fi
}

# =============================================================================
# Verify Configuration
# =============================================================================

verify_config() {
    echo -e "\n${CYAN}══════════════════════════════════════════════════════════════════════${NC}"
    echo -e "${CYAN}                    Configuration Summary${NC}"
    echo -e "${CYAN}══════════════════════════════════════════════════════════════════════${NC}\n"

    if [[ "$USE_PJSIP" == true ]]; then
        echo -e "${GREEN}SIP Driver:${NC} PJSIP (pjsip.conf)"
    else
        echo -e "${GREEN}SIP Driver:${NC} Legacy chan_sip (sip.conf)"
    fi

    echo -e "${GREEN}Nodes configured:${NC} $NUM_NODES"
    echo ""
    echo -e "${YELLOW}Extension Details:${NC}"
    echo -e "${YELLOW}─────────────────────────────────────────────────────────────────────${NC}"
    printf "%-10s %-20s %-20s %-15s\n" "Extension" "Name" "SIP Password" "VM PIN"
    echo -e "${YELLOW}─────────────────────────────────────────────────────────────────────${NC}"

    for ((i=1; i<=NUM_NODES; i++)); do
        printf "%-10s %-20s %-20s %-15s\n"             "${NODE_NUMBERS[$i]}"             "${NODE_NAMES[$i]}"             "${NODE_PASSWORDS[$i]}"             "${NODE_VM_PASSWORDS[$i]}"
    done

    echo -e "${YELLOW}─────────────────────────────────────────────────────────────────────${NC}"
    echo ""

    # Test Asterisk CLI
    if pgrep -x "asterisk" > /dev/null; then
        echo -e "${GREEN}Asterisk Status:${NC} Running"

        if [[ "$USE_PJSIP" == true ]]; then
            echo -e "\n${CYAN}PJSIP Endpoints:${NC}"
            $SUDO asterisk -rx "pjsip show endpoints" 2>/dev/null | grep -E "Endpoint|Unavailable|Not in use|In use" || true
        else
            echo -e "\n${CYAN}SIP Peers:${NC}"
            $SUDO asterisk -rx "sip show peers" 2>/dev/null | head -20 || true
        fi

        echo -e "\n${CYAN}Voicemail Users:${NC}"
        $SUDO asterisk -rx "voicemail show users" 2>/dev/null | head -20 || true
    else
        echo -e "${YELLOW}Asterisk Status:${NC} Not running (start with: asterisk -g or systemctl start asterisk)"
    fi

    echo ""
    echo -e "${CYAN}══════════════════════════════════════════════════════════════════════${NC}"
    echo -e "${CYAN}                    Useful Commands${NC}"
    echo -e "${CYAN}══════════════════════════════════════════════════════════════════════${NC}"
    echo -e "  ${YELLOW}Connect to CLI:${NC}     asterisk -rvvv"
    echo -e "  ${YELLOW}Reload PJSIP:${NC}       asterisk -rx 'pjsip reload'"
    echo -e "  ${YELLOW}Reload Dialplan:${NC}   asterisk -rx 'dialplan reload'"
    echo -e "  ${YELLOW}Show Endpoints:${NC}    asterisk -rx 'pjsip show endpoints'"
    echo -e "  ${YELLOW}Show Peers:${NC}        asterisk -rx 'sip show peers'"
    echo -e "  ${YELLOW}Echo Test:${NC}         Dial 600 from any registered phone"
    echo -e "  ${YELLOW}Voicemail Access:${NC}  Dial *97 from any registered phone"
    echo -e "  ${YELLOW}Config Files:${NC}    /etc/asterisk/"
    echo -e "  ${YELLOW}Logs:${NC}             /var/log/asterisk/"
    echo -e "${CYAN}══════════════════════════════════════════════════════════════════════${NC}"
}

# =============================================================================
# Create Reusable Start Script
# =============================================================================

create_start_script() {
    local start_script="/usr/local/bin/start-asterisk"

    info "Creating reusable start script: $start_script"

    cat << 'EOF' | $SUDO tee "$start_script" > /dev/null
#!/bin/bash
# =============================================================================
# Asterisk Start Script - Reusable launcher for proot-distro Ubuntu
# =============================================================================
# Usage: start-asterisk [start|stop|restart|status|cli|reload]
# =============================================================================

set -e

# Colors
RED='\033[0;31m'
GREEN='\033[0;32m'
YELLOW='\033[1;33m'
BLUE='\033[0;34m'
NC='\033[0m'

ASTERISK_USER="asterisk"
ASTERISK_GROUP="asterisk"
CONF_DIR="/etc/asterisk"

# Detect if we need sudo
if [[ "$EUID" -ne 0 ]]; then
    if command -v sudo &>/dev/null; then
        SUDO="sudo"
    else
        echo -e "${RED}Root or sudo access required${NC}"
        exit 1
    fi
else
    SUDO=""
fi

show_help() {
    echo "Usage: start-asterisk [command]"
    echo ""
    echo "Commands:"
    echo "  start     - Start Asterisk daemon"
    echo "  stop      - Stop Asterisk daemon"
    echo "  restart   - Restart Asterisk daemon"
    echo "  status    - Show Asterisk status"
    echo "  cli       - Connect to Asterisk CLI (interactive)"
    echo "  reload    - Reload all configurations"
    echo "  verify    - Verify configuration files"
    echo "  fixperm   - Fix file permissions"
    echo "  backup    - Backup current configuration"
    echo "  help      - Show this help message"
}

start_asterisk() {
    if pgrep -x "asterisk" > /dev/null; then
        echo -e "${YELLOW}Asterisk is already running${NC}"
        return 0
    fi

    echo -e "${BLUE}Starting Asterisk...${NC}"

    # Ensure permissions are correct
    $SUDO chown -R ${ASTERISK_USER}:${ASTERISK_GROUP} /etc/asterisk 2>/dev/null || true
    $SUDO chown -R ${ASTERISK_USER}:${ASTERISK_GROUP} /var/lib/asterisk 2>/dev/null || true
    $SUDO chown -R ${ASTERISK_USER}:${ASTERISK_GROUP} /var/log/asterisk 2>/dev/null || true
    $SUDO chown -R ${ASTERISK_USER}:${ASTERISK_GROUP} /var/spool/asterisk 2>/dev/null || true

    # Try systemd first
    if command -v systemctl &>/dev/null; then
        $SUDO systemctl start asterisk 2>/dev/null &&         $SUDO systemctl is-active asterisk &>/dev/null &&         echo -e "${GREEN}Asterisk started via systemd${NC}" && return 0
    fi

    # Direct start
    $SUDO asterisk -g 2>/dev/null || true
    sleep 2

    if pgrep -x "asterisk" > /dev/null; then
        echo -e "${GREEN}Asterisk started successfully${NC}"
    else
        echo -e "${RED}Failed to start Asterisk${NC}"
        return 1
    fi
}

stop_asterisk() {
    if ! pgrep -x "asterisk" > /dev/null; then
        echo -e "${YELLOW}Asterisk is not running${NC}"
        return 0
    fi

    echo -e "${BLUE}Stopping Asterisk...${NC}"

    # Try graceful stop first
    $SUDO asterisk -rx "core stop gracefully" 2>/dev/null || true
    sleep 3

    if pgrep -x "asterisk" > /dev/null; then
        # Force stop
        $SUDO asterisk -rx "core stop now" 2>/dev/null || true
        sleep 2
    fi

    if pgrep -x "asterisk" > /dev/null; then
        $SUDO killall -9 asterisk 2>/dev/null || true
        sleep 1
    fi

    if ! pgrep -x "asterisk" > /dev/null; then
        echo -e "${GREEN}Asterisk stopped${NC}"
    else
        echo -e "${RED}Failed to stop Asterisk${NC}"
    fi
}

restart_asterisk() {
    stop_asterisk
    sleep 2
    start_asterisk
}

show_status() {
    if pgrep -x "asterisk" > /dev/null; then
        echo -e "${GREEN}Asterisk is running${NC}"
        echo ""

        # Show version
        $SUDO asterisk -rx "core show version" 2>/dev/null || true
        echo ""

        # Show uptime
        $SUDO asterisk -rx "core show uptime" 2>/dev/null || true
        echo ""

        # Show active channels
        $SUDO asterisk -rx "core show channels" 2>/dev/null | head -10 || true
        echo ""

        # Show PJSIP endpoints or SIP peers
        if $SUDO asterisk -rx "module show like pjsip" 2>/dev/null | grep -q "res_pjsip"; then
            echo -e "${BLUE}PJSIP Endpoints:${NC}"
            $SUDO asterisk -rx "pjsip show endpoints" 2>/dev/null | grep -E "Endpoint|Unavailable|Not in use|In use" || true
        else
            echo -e "${BLUE}SIP Peers:${NC}"
            $SUDO asterisk -rx "sip show peers" 2>/dev/null | head -20 || true
        fi
    else
        echo -e "${RED}Asterisk is not running${NC}"
    fi
}

connect_cli() {
    if ! pgrep -x "asterisk" > /dev/null; then
        echo -e "${RED}Asterisk is not running. Start it first.${NC}"
        return 1
    fi

    echo -e "${GREEN}Connecting to Asterisk CLI...${NC}"
    echo -e "${YELLOW}Type 'exit' or press Ctrl+D to leave${NC}"
    echo ""
    $SUDO asterisk -rvvv
}

reload_all() {
    if ! pgrep -x "asterisk" > /dev/null; then
        echo -e "${RED}Asterisk is not running${NC}"
        return 1
    fi

    echo -e "${BLUE}Reloading configurations...${NC}"

    # Reload PJSIP or SIP
    if $SUDO asterisk -rx "module show like pjsip" 2>/dev/null | grep -q "res_pjsip"; then
        $SUDO asterisk -rx "pjsip reload" 2>/dev/null || true
    else
        $SUDO asterisk -rx "module reload chan_sip.so" 2>/dev/null || true
    fi

    $SUDO asterisk -rx "dialplan reload" 2>/dev/null || true
    $SUDO asterisk -rx "voicemail reload" 2>/dev/null || true
    $SUDO asterisk -rx "core reload" 2>/dev/null || true

    echo -e "${GREEN}All configurations reloaded${NC}"
}

verify_config() {
    echo -e "${BLUE}Verifying configuration files...${NC}"

    local errors=0

    for file in pjsip.conf extensions.conf voicemail.conf; do
        if [[ -f "${CONF_DIR}/${file}" ]]; then
            echo -e "${GREEN}✓${NC} ${file} exists"
        else
            echo -e "${RED}✗${NC} ${file} missing"
            ((errors++))
        fi
    done

    # Check if PJSIP or SIP is used
    if [[ -f "${CONF_DIR}/pjsip.conf" ]]; then
        echo -e "${GREEN}✓${NC} Using PJSIP configuration"
    elif [[ -f "${CONF_DIR}/sip.conf" ]]; then
        echo -e "${GREEN}✓${NC} Using legacy SIP configuration"
    fi

    if [[ $errors -eq 0 ]]; then
        echo -e "${GREEN}All essential configuration files present${NC}"
    else
        echo -e "${RED}${errors} configuration file(s) missing${NC}"
    fi
}

fix_permissions() {
    echo -e "${BLUE}Fixing permissions...${NC}"

    # Ensure user exists
    if ! id -u ${ASTERISK_USER} &>/dev/null; then
        $SUDO groupadd -f ${ASTERISK_GROUP}
        $SUDO useradd -r -d /var/lib/asterisk -g ${ASTERISK_GROUP} -s /bin/false ${ASTERISK_USER} 2>/dev/null || true
        $SUDO usermod -aG audio,dialout ${ASTERISK_USER} 2>/dev/null || true
    fi

    $SUDO chown -R ${ASTERISK_USER}:${ASTERISK_GROUP} /etc/asterisk 2>/dev/null || true
    $SUDO chown -R ${ASTERISK_USER}:${ASTERISK_GROUP} /var/lib/asterisk 2>/dev/null || true
    $SUDO chown -R ${ASTERISK_USER}:${ASTERISK_GROUP} /var/log/asterisk 2>/dev/null || true
    $SUDO chown -R ${ASTERISK_USER}:${ASTERISK_GROUP} /var/spool/asterisk 2>/dev/null || true
    $SUDO chmod -R 640 /etc/asterisk/*.conf 2>/dev/null || true
    $SUDO chmod 750 /etc/asterisk 2>/dev/null || true

    echo -e "${GREEN}Permissions fixed${NC}"
}

backup_config() {
    local backup_dir="${CONF_DIR}/backups/$(date +%Y%m%d_%H%M%S)"

    echo -e "${BLUE}Creating backup at ${backup_dir}...${NC}"

    $SUDO mkdir -p "$backup_dir"

    for file in pjsip.conf sip.conf extensions.conf voicemail.conf modules.conf asterisk.conf; do
        if [[ -f "${CONF_DIR}/${file}" ]]; then
            $SUDO cp "${CONF_DIR}/${file}" "$backup_dir/"
            echo -e "${GREEN}✓${NC} Backed up ${file}"
        fi
    done

    echo -e "${GREEN}Backup complete: ${backup_dir}${NC}"
}

# Main command handler
case "${1:-start}" in
    start)
        start_asterisk
        ;;
    stop)
        stop_asterisk
        ;;
    restart)
        restart_asterisk
        ;;
    status)
        show_status
        ;;
    cli)
        connect_cli
        ;;
    reload)
        reload_all
        ;;
    verify)
        verify_config
        ;;
    fixperm)
        fix_permissions
        ;;
    backup)
        backup_config
        ;;
    help|--help|-h)
        show_help
        ;;
    *)
        echo -e "${RED}Unknown command: $1${NC}"
        show_help
        exit 1
        ;;
esac
EOF

    $SUDO chmod +x "$start_script"
    success "Reusable start script created: $start_script"

    echo -e "\n${CYAN}Start Script Commands:${NC}"
    echo -e "  ${YELLOW}start-asterisk start${NC}    - Start Asterisk"
    echo -e "  ${YELLOW}start-asterisk stop${NC}     - Stop Asterisk"
    echo -e "  ${YELLOW}start-asterisk restart${NC}  - Restart Asterisk"
    echo -e "  ${YELLOW}start-asterisk status${NC}   - Show status"
    echo -e "  ${YELLOW}start-asterisk cli${NC}      - Connect to CLI"
    echo -e "  ${YELLOW}start-asterisk reload${NC}   - Reload configs"
    echo -e "  ${YELLOW}start-asterisk verify${NC}   - Verify configs"
    echo -e "  ${YELLOW}start-asterisk fixperm${NC}  - Fix permissions"
    echo -e "  ${YELLOW}start-asterisk backup${NC}   - Backup configs"
}

# =============================================================================
# Main Installation Flow
# =============================================================================

main() {
    print_banner

    # Check environment
    check_environment

    # Install dependencies
    if ask_yes_no "Install Asterisk and dependencies?" "y"; then
        install_dependencies
    else
        info "Skipping installation. Assuming Asterisk is already installed."
    fi

    # Detect SIP config type
    detect_sip_config

    # Collect node information
    collect_node_info

    # Backup existing configs
    if ask_yes_no "Backup existing configuration files?" "y"; then
        backup_configs
    fi

    # Generate configurations
    echo -e "\n${CYAN}══════════════════════════════════════════════════════════════════════${NC}"
    echo -e "${CYAN}                    Generating Configuration Files${NC}"
    echo -e "${CYAN}══════════════════════════════════════════════════════════════════════${NC}\n"

    if [[ "$USE_PJSIP" == true ]]; then
        generate_pjsip_conf
        ensure_pjsip_loaded
    else
        generate_sip_conf
    fi

    generate_extensions_conf
    generate_voicemail_conf

    # Set permissions
    set_permissions

    # Start Asterisk
    if ask_yes_no "Start Asterisk now?" "y"; then
        start_asterisk
        reload_config
    fi

    # Create reusable start script
    create_start_script

    # Verify and show summary
    verify_config

    echo -e "\n${GREEN}══════════════════════════════════════════════════════════════════════${NC}"
    echo -e "${GREEN}                    Installation Complete!${NC}"
    echo -e "${GREEN}══════════════════════════════════════════════════════════════════════${NC}\n"

    echo -e "${CYAN}Next Steps:${NC}"
    echo -e "  1. Configure your SIP phones with the extension details above"
    echo -e "  2. Test with echo test: Dial 600"
    echo -e "  3. Check voicemail: Dial *97"
    echo -e "  4. Use ${YELLOW}start-asterisk cli${NC} to connect to the Asterisk console"
    echo -e "  5. Use ${YELLOW}start-asterisk status${NC} to check system status"
    echo ""
    echo -e "${CYAN}Configuration files location:${NC} /etc/asterisk/"
    echo -e "${CYAN}Backups location:${NC} /etc/asterisk/backups/"
    echo -e "${CYAN}Logs location:${NC} /var/log/asterisk/"
    echo ""
}

# Run main function
main
