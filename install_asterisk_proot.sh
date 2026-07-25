#!/bin/bash
# =============================================================================
# Asterisk Installer & Configurator for proot-distro Ubuntu
# =============================================================================
# This script installs Asterisk on a proot-distro Ubuntu environment,
# detects whether Asterisk uses pjsip.conf or sip.conf, and generates
# custom configuration files based on user input.
#
# Supports: Ubuntu 24.04+, Ubuntu 26.04, Debian, Raspberry Pi,
#           Termux proot-distro, Asterisk 20/21/22.
#
# Usage: bash install_asterisk_proot.sh
# License: MIT
# =============================================================================

set -euo pipefail

# =============================================================================
# Global Variables
# =============================================================================

RED='\033[0;31m'
GREEN='\033[0;32m'
YELLOW='\033[1;33m'
BLUE='\033[0;34m'
CYAN='\033[0;36m'
MAGENTA='\033[0;35m'
NC='\033[0m' # No Color

SUDO=""
USE_PJSIP=true
DEBUG_MODE=false
NUM_NODES=0

# Arrays for node data (populated in collect_node_info)
declare -a NODE_NUMBERS=()
declare -a NODE_NAMES=()
declare -a NODE_PASSWORDS=()
declare -a NODE_VM_PASSWORDS=()

# Counters for summary
ERRORS=0
WARNINGS=0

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
    ((WARNINGS++)) || true
}

error() {
    echo -e "${RED}[ERROR]${NC} $1"
    ((ERRORS++)) || true
}

fatal() {
    echo -e "${RED}[FATAL]${NC} $1"
    exit 1
}

ask_yes_no() {
    local prompt="$1"
    local default="${2:-y}"
    local response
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
    local max="${3:-99999}"
    local num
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
    local str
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

    # Detect sudo requirement
    if [[ "$EUID" -ne 0 ]]; then
        if command -v sudo &>/dev/null; then
            SUDO="sudo"
            info "Will use sudo for privileged operations"
        else
            fatal "Root or sudo access required. Please run as root or install sudo."
        fi
    else
        SUDO=""
    fi

    # Check if running in proot-distro / Termux
    if [[ -n "${PROOT_DISTRO:-}" ]] || [[ -d /data/data/com.termux/files/usr ]]; then
        success "Detected proot-distro / Termux environment"
    else
        warn "Not in proot-distro. This script is designed for proot-distro Ubuntu but will attempt to continue."
    fi

    # Check OS
    if [[ -f /etc/os-release ]]; then
        # shellcheck source=/dev/null
        source /etc/os-release
        if [[ "$ID" == "ubuntu" ]] || [[ "$ID" == "debian" ]] || [[ "${ID_LIKE:-}" == *"debian"* ]] || [[ "${ID_LIKE:-}" == *"ubuntu"* ]]; then
            success "Detected OS: ${PRETTY_NAME:-Unknown}"
        else
            warn "OS appears to be ${PRETTY_NAME:-Unknown}, not Ubuntu/Debian."
            if ! ask_yes_no "Continue anyway?" "n"; then
                exit 1
            fi
        fi
    fi

    # Architecture info
    info "Architecture: $(uname -m)"
}

# =============================================================================
# Update System & Install Dependencies
# =============================================================================

install_dependencies() {
    info "Installing Asterisk and dependencies..."

    $SUDO apt-get update -y || fatal "Failed to update package lists. Check your internet connection."

    # Install core Asterisk packages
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
        net-tools \
        iproute2 \
        || true

    # Verify voicemail module availability
    local voicemail_found=false
    if dpkg -L asterisk-modules 2>/dev/null | grep -q app_voicemail || \
       dpkg -L asterisk 2>/dev/null | grep -q app_voicemail || \
       find /usr/lib/asterisk/modules -name "app_voicemail*.so" -print -quit 2>/dev/null | grep -q .; then
        voicemail_found=true
    fi

    if [[ "$voicemail_found" != true ]]; then
        warn "Voicemail module (app_voicemail) may not be installed. Attempting to install..."
        $SUDO apt-get install -y asterisk-voicemail 2>/dev/null || true
    fi

    # Verify Asterisk binary
    if ! command -v asterisk &>/dev/null; then
        fatal "Asterisk installation failed. The 'asterisk' command was not found."
    fi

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

    if [[ -f "$conf_dir/pjsip.conf" ]]; then
        USE_PJSIP=true
        success "PJSIP configuration detected (pjsip.conf exists)"
    elif [[ -f "$conf_dir/sip.conf" ]]; then
        if $SUDO asterisk -rx "module show like pjsip" 2>/dev/null | grep -q "res_pjsip"; then
            USE_PJSIP=true
            success "PJSIP module loaded, using pjsip.conf"
        else
            USE_PJSIP=false
            success "Legacy chan_sip detected, using sip.conf"
        fi
    else
        local version
        version=$(asterisk -V 2>/dev/null | grep -oP '\d+' | head -1 || echo "")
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

    NUM_NODES=$(ask_number "How many SIP nodes (extensions) do you want to configure?" 1 99999)

    NODE_NUMBERS=()
    NODE_NAMES=()
    NODE_PASSWORDS=()
    NODE_VM_PASSWORDS=()

    for ((i=1; i<=NUM_NODES; i++)); do
        echo -e "\n${YELLOW}--- Node $i of $NUM_NODES ---${NC}"

        local default_ext=$((1000 + i))
        local ext
        ext=$(ask_number "Extension number for node $i" 1000 99999)
        NODE_NUMBERS+=("$ext")

        local name
        name=$(ask_string "Display name for extension $ext" "User $ext")
        NODE_NAMES+=("$name")

        local pass
        pass=$(ask_string "SIP password for extension $ext" "secret${ext}")
        NODE_PASSWORDS+=("$pass")

        local vm_pass
        vm_pass=$(ask_string "Voicemail PIN for extension $ext" "${ext}")
        NODE_VM_PASSWORDS+=("$vm_pass")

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

    local files=(
        pjsip.conf sip.conf extensions.conf voicemail.conf
        modules.conf asterisk.conf rtp.conf codecs.conf
        indications.conf logger.conf manager.conf
    )

    for file in "${files[@]}"; do
        if [[ -f "$conf_dir/$file" ]]; then
            $SUDO cp "$conf_dir/$file" "$backup_dir/"
            success "Backed up $file"
        fi
    done

    success "Backups saved to $backup_dir"
}

# =============================================================================
# Generate PJSIP Configuration
# =============================================================================

generate_pjsip_conf() {
    local conf_file="/etc/asterisk/pjsip.conf"

    info "Generating pjsip.conf..."

    # Base configuration with NAT support and correct transport
    cat << 'EOF' | $SUDO tee "$conf_file" > /dev/null
; =============================================================================
; PJSIP Configuration - Auto-generated by Asterisk Installer
; =============================================================================
; Dynamic endpoints for Android SIP clients (Linphone, Zoiper, MizuDroid, CSipSimple)
; NAT enabled by default for mobile / Wi-Fi roaming.
; =============================================================================

; -----------------------------------------------------------------------------
; Transport definitions
; -----------------------------------------------------------------------------
[transport-udp]
type=transport
protocol=udp
bind=0.0.0.0:5060

;[transport-tcp]
;type=transport
;protocol=tcp
;bind=0.0.0.0:5060

;[transport-tls]
;type=transport
;protocol=tls
;bind=0.0.0.0:5061
;cert_file=/etc/asterisk/keys/asterisk.pem
;priv_key_file=/etc/asterisk/keys/asterisk.pem
;method=tlsv1_2

; =============================================================================
; Endpoint Template (NAT-enabled for mobile clients)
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
callerid=Anonymous <Anonymous>
; NAT support — critical for Android SIP clients on Wi-Fi / mobile data
rtp_symmetric=yes
force_rport=yes
rewrite_contact=yes
; Keep NAT mappings alive
rtp_keepalive=30

; =============================================================================
; Auth Template
; =============================================================================
[auth-template](!)
type=auth
auth_type=userpass

; =============================================================================
; AOR Template — dynamic registration only (no static contact=)
; =============================================================================
[aor-template](!)
type=aor
max_contacts=1
remove_existing=yes
qualify_frequency=30
default_expiration=120
minimum_expiration=60
maximum_expiration=3600
support_path=yes
EOF

    # Generate per-extension objects
    for ((i=0; i<NUM_NODES; i++)); do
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
EOF
    done

    $SUDO chown asterisk:asterisk "$conf_file"
    $SUDO chmod 640 "$conf_file"
    success "pjsip.conf generated with $NUM_NODES dynamic endpoints"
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
nat=force_rport,comedia
language=en
relaxdtmf=yes
rtptimeout=60
rtpholdtimeout=300
disallow=all
allow=ulaw
allow=alaw
allow=opus
;externip=YOUR_PUBLIC_IP
;localnet=192.168.0.0/255.255.0.0

[peer-template](!)
type=friend
host=dynamic
context=from-internal
dtmfmode=rfc4733
sendrpid=yes
trustrpid=yes
nat=yes
directmedia=no
canreinvite=no
EOF

    for ((i=0; i<NUM_NODES; i++)); do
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
CONFERENCE_NUM=800
ECHO_TEST_NUM=600
MOH_TEST_NUM=601

; =============================================================================
; Internal Context — Extension-to-Extension Calls & Services
; =============================================================================
[from-internal]

; --- Echo Test (600) ---------------------------------------------------------
exten => 600,1,NoOp(Echo Test)
 same => n,Answer()
 same => n,Playback(demo-echotest)
 same => n,Echo()
 same => n,Playback(demo-echodone)
 same => n,Hangup()

; --- Music on Hold Test (601) ------------------------------------------------
exten => 601,1,NoOp(Music on Hold Test)
 same => n,Answer()
 same => n,MusicOnHold()
 same => n,Hangup()

; --- Conference Room (800) ---------------------------------------------------
exten => 800,1,NoOp(Conference Room)
 same => n,Answer()
 same => n,ConfBridge(1)
 same => n,Hangup()

; --- Voicemail Access (*97) --------------------------------------------------
exten => *97,1,NoOp(Voicemail Main — own mailbox)
 same => n,Answer()
 same => n,VoiceMailMain(${CALLERID(num)}@default,s)
 same => n,Hangup()

; --- Voicemail Access other mailbox (*98) ------------------------------------
exten => *98,1,NoOp(Voicemail Main — other mailbox)
 same => n,Answer()
 same => n,VoiceMailMain(@default)
 same => n,Hangup()

; --- Hangup Handler (global) -------------------------------------------------
exten => h,1,NoOp(Call ended — ${CALLERID(num)} -> ${EXTEN}, Status: ${DIALSTATUS})
 same => n,Hangup()
EOF

    # Generate per-extension dial rules with busy/no-answer/unavailable handlers
    for ((i=0; i<NUM_NODES; i++)); do
        local ext="${NODE_NUMBERS[$i]}"
        local name="${NODE_NAMES[$i]}"

        if [[ "$USE_PJSIP" == true ]]; then
            cat << EOF | $SUDO tee -a "$conf_file" > /dev/null

; --- Extension ${ext} — ${name} ----------------------------------------------
exten => ${ext},1,NoOp(Call to ${name} at extension ${ext})
 same => n,Dial(PJSIP/${ext},${RING_TIME},tT)
 same => n,GotoIf($[ "${DIALSTATUS}" = "BUSY" ]?busy)
 same => n,GotoIf($[ "${DIALSTATUS}" = "NOANSWER" ]?noanswer)
 same => n,GotoIf($[ "${DIALSTATUS}" = "UNAVAILABLE" ]?unavailable)
 same => n,GotoIf($[ "${DIALSTATUS}" = "CHANUNAVAIL" ]?unavailable)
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

; --- Extension ${ext} — ${name} ----------------------------------------------
exten => ${ext},1,NoOp(Call to ${name} at extension ${ext})
 same => n,Dial(SIP/${ext},${RING_TIME},tT)
 same => n,GotoIf($[ "${DIALSTATUS}" = "BUSY" ]?busy)
 same => n,GotoIf($[ "${DIALSTATUS}" = "NOANSWER" ]?noanswer)
 same => n,GotoIf($[ "${DIALSTATUS}" = "UNAVAILABLE" ]?unavailable)
 same => n,GotoIf($[ "${DIALSTATUS}" = "CHANUNAVAIL" ]?unavailable)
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

    # Footer with invalid / timeout handlers and external contexts
    cat << 'EOF' | $SUDO tee -a "$conf_file" > /dev/null

; --- Invalid Extension Handler -----------------------------------------------
exten => i,1,NoOp(Invalid extension dialed: ${EXTEN})
 same => n,Playback(pbx-invalid)
 same => n,Hangup()

; --- Timeout Handler ---------------------------------------------------------
exten => t,1,NoOp(Timeout waiting for input)
 same => n,Playback(vm-goodbye)
 same => n,Hangup()

; =============================================================================
; Incoming Context (for external calls / trunks)
; =============================================================================
[incoming]
exten => s,1,NoOp(Incoming call)
 same => n,Answer()
 same => n,Playback(enter-ext-of-person)
 same => n,WaitExten(10)
 same => n,Hangup()

; =============================================================================
; Default Context (minimal safety net)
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
; Storage formats (wav49 = GSM-in-WAV, best compatibility)
format=wav49|gsm|wav
; Do not attach voicemail to email by default (no MTA configured)
attach=no
; Maximum messages per folder
maxmsg=100
; Maximum message length (seconds)
maxsecs=300
; Minimum message length
minsecs=3
; Maximum greeting length
maxgreet=60
; Allow operator exit
operator=yes
; Review message before saving
review=yes
; Say caller ID
saycid=yes
; Say envelope (date/time)
envelope=yes
; Say duration
sayduration=yes
; Skip milliseconds in duration
saydurationm=2
; Allow dialout from voicemail (disabled by default)
;dialout=from-internal
; Allow callback from voicemail (disabled by default)
;callback=from-internal
; Exit context
;exitcontext=from-internal
; Force name recording
forcename=yes
; Force greeting recording
forcegreetings=no
; Next message after delete
nextaftercmd=yes
; Delete message after sending to email
;delete=yes
; Call screening (off by default)
;callscreen=yes
; ---------------------------------------------------------------------------
; Email settings (enable only if you have a working mail server / relay)
; ---------------------------------------------------------------------------
;serveremail=asterisk@localhost
;fromstring=Asterisk PBX
;emailsubject=[PBX] New voicemail ${VM_MSGNUM} in mailbox ${VM_MAILBOX}
;emailbody=Dear ${VM_NAME}:\n\nYou have a new voicemail ${VM_DUR} long in mailbox ${VM_MAILBOX}\nfrom ${VM_CIDNAME} <${VM_CIDNUM}> on ${VM_DATE}.\n\n--Asterisk PBX\n
; ---------------------------------------------------------------------------
; SMTP server (if not using local sendmail)
;smtpserver=localhost
;smtpport=25
;authuser=
;authpass=
; ---------------------------------------------------------------------------
; Context: default
; ---------------------------------------------------------------------------
[default]
EOF

    for ((i=0; i<NUM_NODES; i++)); do
        local ext="${NODE_NUMBERS[$i]}"
        local name="${NODE_NAMES[$i]}"
        local vm_pass="${NODE_VM_PASSWORDS[$i]}"

        cat << EOF | $SUDO tee -a "$conf_file" > /dev/null
; Extension ${ext} — ${name}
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

    info "Ensuring PJSIP modules are loaded and modules.conf is valid..."

    # Remove any noload lines for PJSIP modules
    if [[ -f "$modules_conf" ]]; then
        if grep -qiE "^noload\s*=>\s*.*pjsip" "$modules_conf" 2>/dev/null; then
            warn "Found noload entries for PJSIP modules in modules.conf — removing them"
            $SUDO sed -i '/^[[:space:]]*noload[[:space:]]*=>[[:space:]]*.*pjsip/d' "$modules_conf"
        fi
    fi

    # Ensure modules.conf exists with autoload=yes and required modules
    if [[ ! -f "$modules_conf" ]]; then
        cat << 'EOF' | $SUDO tee "$modules_conf" > /dev/null
[modules]
autoload=yes
; ---------------------------------------------------------------------------
; Explicitly ensure critical PJSIP modules are loaded
; ---------------------------------------------------------------------------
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
        success "Created modules.conf with autoload=yes and PJSIP modules"
    else
        # Verify autoload=yes is present
        if ! grep -qiE "^[[:space:]]*autoload[[:space:]]*=[[:space:]]*yes" "$modules_conf"; then
            warn "autoload=yes not found in modules.conf — prepending it"
            $SUDO sed -i '1s/^/[modules]\nautoload=yes\n/' "$modules_conf" 2>/dev/null || true
        fi

        # Ensure chan_pjsip.so is not noloaded and ideally loaded explicitly
        if ! grep -q "load => chan_pjsip.so" "$modules_conf" 2>/dev/null; then
            echo "load => chan_pjsip.so" | $SUDO tee -a "$modules_conf" > /dev/null
        fi
        success "PJSIP module configuration verified in modules.conf"
    fi
}

# =============================================================================
# Set Permissions
# =============================================================================

set_permissions() {
    info "Setting Asterisk file permissions..."

    # Ensure asterisk user and group exist
    if ! getent group asterisk &>/dev/null; then
        $SUDO groupadd -f asterisk
    fi
    if ! id -u asterisk &>/dev/null; then
        $SUDO useradd -r -d /var/lib/asterisk -g asterisk -s /bin/false asterisk 2>/dev/null || true
        $SUDO usermod -aG audio,dialout asterisk 2>/dev/null || true
    fi

    # Ownership
    $SUDO chown -R asterisk:asterisk /etc/asterisk 2>/dev/null || true
    $SUDO chown -R asterisk:asterisk /var/lib/asterisk 2>/dev/null || true
    $SUDO chown -R asterisk:asterisk /var/log/asterisk 2>/dev/null || true
    $SUDO chown -R asterisk:asterisk /var/spool/asterisk 2>/dev/null || true
    $SUDO chown -R asterisk:asterisk /usr/share/asterisk 2>/dev/null || true

    # Permissions — never expose passwords
    $SUDO chmod 750 /etc/asterisk 2>/dev/null || true
    $SUDO chmod 640 /etc/asterisk/*.conf 2>/dev/null || true
    $SUDO chmod 644 /etc/asterisk/*.ael 2>/dev/null || true
    $SUDO chmod -R 750 /var/spool/asterisk 2>/dev/null || true
    $SUDO chmod -R 755 /var/log/asterisk 2>/dev/null || true

    success "Permissions set securely"
}

# =============================================================================
# Start Asterisk (multi-method, no systemd assumption)
# =============================================================================

start_asterisk() {
    info "Starting Asterisk..."

    if pgrep -x "asterisk" > /dev/null; then
        warn "Asterisk is already running"
        return 0
    fi

    # Method 1: systemd
    if command -v systemctl &>/dev/null; then
        $SUDO systemctl enable asterisk 2>/dev/null || true
        if $SUDO systemctl start asterisk 2>/dev/null; then
            sleep 2
            if $SUDO systemctl is-active asterisk &>/dev/null; then
                success "Asterisk started via systemctl"
                return 0
            fi
        fi
    fi

    # Method 2: service command
    if command -v service &>/dev/null; then
        if $SUDO service asterisk start 2>/dev/null; then
            sleep 2
            if pgrep -x "asterisk" > /dev/null; then
                success "Asterisk started via service command"
                return 0
            fi
        fi
    fi

    # Method 3: manual daemon start
    if command -v asterisk &>/dev/null; then
        info "Attempting manual start with asterisk -g ..."
        $SUDO asterisk -g 2>/dev/null || true
        sleep 3
        if pgrep -x "asterisk" > /dev/null; then
            success "Asterisk started manually (asterisk -g)"
            return 0
        fi
    fi

    error "Could not start Asterisk automatically."
    return 1
}

# =============================================================================
# Reload Configuration
# =============================================================================

reload_config() {
    info "Reloading Asterisk configuration..."

    if ! pgrep -x "asterisk" > /dev/null; then
        warn "Asterisk not running. Configuration will be loaded on next start."
        return 1
    fi

    # Order matters: core first, then PJSIP, then dialplan, then voicemail
    $SUDO asterisk -rx "core reload" 2>/dev/null || warn "core reload failed"

    if [[ "$USE_PJSIP" == true ]]; then
        $SUDO asterisk -rx "pjsip reload" 2>/dev/null || warn "pjsip reload failed"
    else
        $SUDO asterisk -rx "module reload chan_sip.so" 2>/dev/null || warn "chan_sip reload failed"
    fi

    $SUDO asterisk -rx "dialplan reload" 2>/dev/null || warn "dialplan reload failed"
    $SUDO asterisk -rx "voicemail reload" 2>/dev/null || warn "voicemail reload failed"

    success "Configuration reloaded"
}

# =============================================================================
# Enable SIP Debug Mode
# =============================================================================

enable_debug_mode() {
    if [[ "$DEBUG_MODE" != true ]]; then
        return 0
    fi

    if ! pgrep -x "asterisk" > /dev/null; then
        warn "Cannot enable SIP debug — Asterisk is not running"
        return 1
    fi

    info "Enabling SIP debug mode (pjsip set logger on)..."
    $SUDO asterisk -rx "pjsip set logger on" 2>/dev/null || true
    $SUDO asterisk -rx "core set verbose 5" 2>/dev/null || true
    $SUDO asterisk -rx "core set debug 5" 2>/dev/null || true
    success "SIP debug mode enabled — logs will show full PJSIP traffic"
}

# =============================================================================
# Verify Asterisk Health (binary, version, CLI, modules, port, syntax)
# =============================================================================

verify_asterisk_health() {
    echo -e "\n${CYAN}══════════════════════════════════════════════════════════════════════${NC}"
    echo -e "${CYAN}                    Asterisk Health Check${NC}"
    echo -e "${CYAN}══════════════════════════════════════════════════════════════════════${NC}\n"

    local health_ok=true

    # 1. Binary check
    if command -v asterisk &>/dev/null; then
        success "Asterisk binary found: $(command -v asterisk)"
    else
        error "Asterisk binary NOT found in PATH"
        health_ok=false
    fi

    # 2. Version check
    local ast_version
    ast_version=$(asterisk -V 2>/dev/null | head -1 || echo "")
    if [[ -n "$ast_version" ]]; then
        success "Asterisk version: $ast_version"
    else
        error "Could not determine Asterisk version"
        health_ok=false
    fi

    # 3. Process check
    if pgrep -x "asterisk" > /dev/null; then
        success "Asterisk process is running"
    else
        error "Asterisk process is NOT running"
        health_ok=false
    fi

    # 4. CLI access check
    if $SUDO asterisk -rx "core show version" &>/dev/null; then
        success "Asterisk CLI is accessible"
    else
        error "Asterisk CLI is NOT accessible (permissions or crash?)"
        health_ok=false
    fi

    # 5. PJSIP module check
    if [[ "$USE_PJSIP" == true ]]; then
        if $SUDO asterisk -rx "module show like pjsip" 2>/dev/null | grep -q "chan_pjsip"; then
            success "chan_pjsip module is loaded"
        else
            error "chan_pjsip module is NOT loaded — PJSIP calls will fail"
            health_ok=false
        fi
    fi

    # 6. Network port check
    if command -v ss &>/dev/null; then
        if ss -tlnp 2>/dev/null | grep -q ":5060"; then
            success "Port 5060/UDP is listening"
        else
            warn "Port 5060 does not appear to be listening (may need restart)"
        fi
    elif command -v netstat &>/dev/null; then
        if netstat -tlnp 2>/dev/null | grep -q ":5060"; then
            success "Port 5060/UDP is listening"
        else
            warn "Port 5060 does not appear to be listening (may need restart)"
        fi
    else
        warn "Cannot verify port 5060 (ss/netstat not installed)"
    fi

    # 7. Configuration syntax check (lightweight)
    if [[ -f /etc/asterisk/extensions.conf ]]; then
        success "extensions.conf exists"
    else
        error "extensions.conf is missing"
        health_ok=false
    fi

    if [[ "$USE_PJSIP" == true ]] && [[ -f /etc/asterisk/pjsip.conf ]]; then
        success "pjsip.conf exists"
    elif [[ "$USE_PJSIP" != true ]] && [[ -f /etc/asterisk/sip.conf ]]; then
        success "sip.conf exists"
    else
        error "SIP configuration file is missing"
        health_ok=false
    fi

    if [[ -f /etc/asterisk/voicemail.conf ]]; then
        success "voicemail.conf exists"
    else
        error "voicemail.conf is missing"
        health_ok=false
    fi

    # 8. Permissions check
    if [[ "$(stat -c '%U:%G' /etc/asterisk 2>/dev/null)" == "asterisk:asterisk" ]]; then
        success "Asterisk owns /etc/asterisk"
    else
        warn "/etc/asterisk ownership may be incorrect"
    fi

    echo ""
    if [[ "$health_ok" == true ]]; then
        success "Health check PASSED"
    else
        error "Health check FAILED — review errors above"
    fi
}

# =============================================================================
# Verify Configuration & Show PJSIP Status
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
    printf "%-12s %-22s %-18s\n" "Extension" "Name" "VM PIN"
    echo -e "${YELLOW}─────────────────────────────────────────────────────────────────────${NC}"

    for ((i=0; i<NUM_NODES; i++)); do
        printf "%-12s %-22s %-18s\n" \
            "${NODE_NUMBERS[$i]}" \
            "${NODE_NAMES[$i]}" \
            "${NODE_VM_PASSWORDS[$i]}"
    done

    echo -e "${YELLOW}─────────────────────────────────────────────────────────────────────${NC}"
    echo ""

    # PJSIP / SIP status display
    if pgrep -x "asterisk" > /dev/null; then
        echo -e "${GREEN}Asterisk Status:${NC} Running"

        if [[ "$USE_PJSIP" == true ]]; then
            echo -e "\n${CYAN}── PJSIP Transports ──${NC}"
            $SUDO asterisk -rx "pjsip show transports" 2>/dev/null || true

            echo -e "\n${CYAN}── PJSIP Endpoints ──${NC}"
            local endpoint_output
            endpoint_output=$($SUDO asterisk -rx "pjsip show endpoints" 2>/dev/null || true)
            echo "$endpoint_output"

            # Critical check: if endpoints list is effectively empty
            if ! echo "$endpoint_output" | grep -qE "^[[:space:]]*[0-9]+"; then
                echo ""
                error "NO ENDPOINTS FOUND — this usually means:"
                error "  1. pjsip.conf was not loaded (check 'pjsip show transports')"
                error "  2. chan_pjsip.so is not loaded (check 'module show like pjsip')"
                error "  3. Asterisk failed to parse pjsip.conf (check /var/log/asterisk/messages)"
                error "  4. A syntax error exists in the generated configuration"
            else
                success "Endpoints are registered in Asterisk"
            fi

            echo -e "\n${CYAN}── PJSIP Contacts ──${NC}"
            $SUDO asterisk -rx "pjsip show contacts" 2>/dev/null || true

            echo -e "\n${CYAN}── PJSIP AORs ──${NC}"
            $SUDO asterisk -rx "pjsip show aors" 2>/dev/null || true
        else
            echo -e "\n${CYAN}── SIP Peers ──${NC}"
            $SUDO asterisk -rx "sip show peers" 2>/dev/null | head -20 || true
        fi

        echo -e "\n${CYAN}── Voicemail Users ──${NC}"
        $SUDO asterisk -rx "voicemail show users" 2>/dev/null | head -20 || true
    else
        warn "Asterisk is not running — cannot display live status."
        warn "Start Asterisk with: start-asterisk start"
    fi

    echo ""
    echo -e "${CYAN}══════════════════════════════════════════════════════════════════════${NC}"
    echo -e "${CYAN}                    Useful Commands${NC}"
    echo -e "${CYAN}══════════════════════════════════════════════════════════════════════${NC}"
    echo -e "  ${YELLOW}Connect to CLI:${NC}     asterisk -rvvv"
    echo -e "  ${YELLOW}Reload PJSIP:${NC}       asterisk -rx 'pjsip reload'"
    echo -e "  ${YELLOW}Reload Dialplan:${NC}   asterisk -rx 'dialplan reload'"
    echo -e "  ${YELLOW}Show Endpoints:${NC}    asterisk -rx 'pjsip show endpoints'"
    echo -e "  ${YELLOW}Show Contacts:${NC}    asterisk -rx 'pjsip show contacts'"
    echo -e "  ${YELLOW}Show Transports:${NC}  asterisk -rx 'pjsip show transports'"
    echo -e "  ${YELLOW}Show Peers:${NC}        asterisk -rx 'sip show peers'"
    echo -e "  ${YELLOW}Echo Test:${NC}         Dial 600 from any registered phone"
    echo -e "  ${YELLOW}Conference:${NC}        Dial 800 from any registered phone"
    echo -e "  ${YELLOW}Voicemail Access:${NC}  Dial *97 from any registered phone"
    echo -e "  ${YELLOW}Config Files:${NC}      /etc/asterisk/"
    echo -e "  ${YELLOW}Logs:${NC}             /var/log/asterisk/"
    echo -e "  ${YELLOW}Backups:${NC}          /etc/asterisk/backups/"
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
# Usage: start-asterisk [start|stop|restart|status|cli|reload|verify|fixperm|backup|help]
# =============================================================================

set -euo pipefail

RED='\033[0;31m'
GREEN='\033[0;32m'
YELLOW='\033[1;33m'
BLUE='\033[0;34m'
NC='\033[0m'

ASTERISK_USER="asterisk"
ASTERISK_GROUP="asterisk"
CONF_DIR="/etc/asterisk"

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

    $SUDO chown -R "${ASTERISK_USER}:${ASTERISK_GROUP}" /etc/asterisk 2>/dev/null || true
    $SUDO chown -R "${ASTERISK_USER}:${ASTERISK_GROUP}" /var/lib/asterisk 2>/dev/null || true
    $SUDO chown -R "${ASTERISK_USER}:${ASTERISK_GROUP}" /var/log/asterisk 2>/dev/null || true
    $SUDO chown -R "${ASTERISK_USER}:${ASTERISK_GROUP}" /var/spool/asterisk 2>/dev/null || true

    if command -v systemctl &>/dev/null; then
        if $SUDO systemctl start asterisk 2>/dev/null && $SUDO systemctl is-active asterisk &>/dev/null; then
            echo -e "${GREEN}Asterisk started via systemd${NC}"
            return 0
        fi
    fi

    if command -v service &>/dev/null; then
        if $SUDO service asterisk start 2>/dev/null; then
            sleep 2
            if pgrep -x "asterisk" > /dev/null; then
                echo -e "${GREEN}Asterisk started via service${NC}"
                return 0
            fi
        fi
    fi

    $SUDO asterisk -g 2>/dev/null || true
    sleep 3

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

    $SUDO asterisk -rx "core stop gracefully" 2>/dev/null || true
    sleep 3

    if pgrep -x "asterisk" > /dev/null; then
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
        $SUDO asterisk -rx "core show version" 2>/dev/null || true
        echo ""
        $SUDO asterisk -rx "core show uptime" 2>/dev/null || true
        echo ""
        $SUDO asterisk -rx "core show channels" 2>/dev/null | head -10 || true
        echo ""

        if $SUDO asterisk -rx "module show like pjsip" 2>/dev/null | grep -q "res_pjsip"; then
            echo -e "${BLUE}PJSIP Endpoints:${NC}"
            $SUDO asterisk -rx "pjsip show endpoints" 2>/dev/null | grep -E "Endpoint|Unavailable|Not in use|In use" || true
            echo ""
            $SUDO asterisk -rx "pjsip show transports" 2>/dev/null || true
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

    $SUDO asterisk -rx "core reload" 2>/dev/null || true

    if $SUDO asterisk -rx "module show like pjsip" 2>/dev/null | grep -q "res_pjsip"; then
        $SUDO asterisk -rx "pjsip reload" 2>/dev/null || true
    else
        $SUDO asterisk -rx "module reload chan_sip.so" 2>/dev/null || true
    fi

    $SUDO asterisk -rx "dialplan reload" 2>/dev/null || true
    $SUDO asterisk -rx "voicemail reload" 2>/dev/null || true

    echo -e "${GREEN}All configurations reloaded${NC}"
}

verify_config() {
    echo -e "${BLUE}Verifying configuration files...${NC}"
    local errors=0
    for file in pjsip.conf extensions.conf voicemail.conf modules.conf; do
        if [[ -f "${CONF_DIR}/${file}" ]]; then
            echo -e "${GREEN}✓${NC} ${file} exists"
        else
            echo -e "${RED}✗${NC} ${file} missing"
            ((errors++)) || true
        fi
    done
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
    if ! getent group "${ASTERISK_GROUP}" &>/dev/null; then
        $SUDO groupadd -f "${ASTERISK_GROUP}"
    fi
    if ! id -u "${ASTERISK_USER}" &>/dev/null; then
        $SUDO useradd -r -d /var/lib/asterisk -g "${ASTERISK_GROUP}" -s /bin/false "${ASTERISK_USER}" 2>/dev/null || true
        $SUDO usermod -aG audio,dialout "${ASTERISK_USER}" 2>/dev/null || true
    fi
    $SUDO chown -R "${ASTERISK_USER}:${ASTERISK_GROUP}" /etc/asterisk 2>/dev/null || true
    $SUDO chown -R "${ASTERISK_USER}:${ASTERISK_GROUP}" /var/lib/asterisk 2>/dev/null || true
    $SUDO chown -R "${ASTERISK_USER}:${ASTERISK_GROUP}" /var/log/asterisk 2>/dev/null || true
    $SUDO chown -R "${ASTERISK_USER}:${ASTERISK_GROUP}" /var/spool/asterisk 2>/dev/null || true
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

case "${1:-start}" in
    start)   start_asterisk ;;
    stop)    stop_asterisk ;;
    restart) restart_asterisk ;;
    status)  show_status ;;
    cli)     connect_cli ;;
    reload)  reload_all ;;
    verify)  verify_config ;;
    fixperm) fix_permissions ;;
    backup)  backup_config ;;
    help|--help|-h) show_help ;;
    *)
        echo -e "${RED}Unknown command: $1${NC}"
        show_help
        exit 1
        ;;
esac
EOF

    $SUDO chmod +x "$start_script"
    success "Reusable start script created: $start_script"
}

# =============================================================================
# Print Final Summary
# =============================================================================

print_final_summary() {
    echo -e "\n${GREEN}══════════════════════════════════════════════════════════════════════${NC}"
    echo -e "${GREEN}                    Installation Complete!${NC}"
    echo -e "${GREEN}══════════════════════════════════════════════════════════════════════${NC}\n"

    if [[ $ERRORS -gt 0 ]]; then
        echo -e "${RED}Errors encountered: $ERRORS${NC}"
    fi
    if [[ $WARNINGS -gt 0 ]]; then
        echo -e "${YELLOW}Warnings encountered: $WARNINGS${NC}"
    fi
    if [[ $ERRORS -eq 0 && $WARNINGS -eq 0 ]]; then
        echo -e "${GREEN}✓ No errors or warnings.${NC}"
    fi

    echo ""
    echo -e "${CYAN}Next Steps:${NC}"
    echo -e "  1. Configure your Android SIP client (Linphone / Zoiper / MizuDroid / CSipSimple):"
    echo -e "     • Username: <extension> (e.g. 1001)"
    echo -e "     • Domain:   <IP of this machine>:5060"
    echo -e "     • Transport: UDP"
    echo -e "     • Auth user: same as username"
    echo -e "     • Password:  as configured above"
    echo -e "  2. Test with echo test: Dial 600"
    echo -e "  3. Test conference:    Dial 800"
    echo -e "  4. Check voicemail:    Dial *97"
    echo -e "  5. Use ${YELLOW}start-asterisk cli${NC} to connect to the Asterisk console"
    echo -e "  6. Use ${YELLOW}start-asterisk status${NC} to check system status"
    echo ""
    echo -e "${CYAN}Configuration files:${NC} /etc/asterisk/"
    echo -e "${CYAN}Backups:${NC}           /etc/asterisk/backups/"
    echo -e "${CYAN}Logs:${NC}              /var/log/asterisk/"
    echo ""
}

# =============================================================================
# Main Installation Flow
# =============================================================================

main() {
    print_banner

    check_environment

    if ask_yes_no "Install Asterisk and dependencies?" "y"; then
        install_dependencies
    else
        info "Skipping installation. Assuming Asterisk is already installed."
    fi

    detect_sip_config

    if ask_yes_no "Enable SIP debug mode? (logs all PJSIP traffic)" "n"; then
        DEBUG_MODE=true
    fi

    collect_node_info

    # Automatic backup before any modification
    backup_configs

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

    set_permissions

    if ask_yes_no "Start Asterisk now?" "y"; then
        start_asterisk
        reload_config
        enable_debug_mode
    fi

    verify_asterisk_health
    verify_config
    create_start_script
    print_final_summary
}

# Run main
main "$@"
