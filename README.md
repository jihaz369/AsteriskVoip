
Nouvelle discussion
Plugins
Tâches planifiées

Réduire
Kimi Work
Kimi Code

Kimi Claw

Discussions
Toutes les discussions
GitHub 说明文档

Context HTML README

Full Readme

Flutter APK功能缺失

Modem WAV Encoder/Decoder

Flutter Modem WAV Encoder

Flutter CI Build for Ham Radio

Flutter APK CI Build

Flutter CI for Encrypted Radio

Modular HoloRadio Project Structure

Request Full Project Files

Asterisk Installer Script

Flutter File Generation

HoloModem File System Build

Android APK Build Script


Invite to Earn
Up to 1-year K3 Credits

GitHub 说明文档
Create a bash script to install asterisk and modified 3 (​pjsip.conf extensions.conf, voicemail.conf  ,​essential files for first setup, ask before number of nodes ,then ask about username password to set for each nodes ,see if asterisk use pjsip.conf or sip.conf before modification files ,using proot-distro Ubuntu, reusable bash script to start with asterisk
Modifier
Copier
Partager
Avatar
Kimi
I'll create a comprehensive bash script for installing and configuring Asterisk on proot-distro Ubuntu. Let me first check current Asterisk configuration practices to ensure the script is accurate.
Rechercher sur le web
Asterisk pjsip.conf vs sip.conf 2026 default Asterisk essential configuration files pjsip extensions voicemail proot-distro Ubuntu install Asterisk
23 résultats
Exécuter le code Python
Voici votre script bash complet et réutilisable pour installer et configurer Asterisk sur proot-distro Ubuntu !
📋 Résumé du script
Le script install_asterisk_proot.sh fait tout cela automatiquement :
🔍 Détection intelligente
Vérifie si Asterisk utilise pjsip.conf ou sip.conf avant toute modification — PJSIP est le standard moderne (Asterisk 19+), mais le script détecte aussi le legacy chan_sip
Détecte l'environnement proot-distro Ubuntu
📦 Installation
Installe Asterisk + modules + codecs + dépendances via apt
Gère les permissions utilisateur asterisk
🎤 Questions interactives
Nombre de nœuds (extensions SIP) souhaités
Pour chaque nœud : numéro d'extension, nom d'affichage, mot de passe SIP, PIN voicemail
📝 Génération des 3 fichiers essentiels
Feuilles de calcul
Fichier	Contenu généré
pjsip.conf	Transports UDP, authentification, AOR, endpoints PJSIP
extensions.conf	Dialplan avec appel inter-extensions, test écho (600), voicemail (*97), conférence (800)
voicemail.conf	Boîtes vocales avec PIN personnalisés
🚀 Script réutilisable start-asterisk
Créé automatiquement avec les commandes :
start-asterisk start — Démarrer
start-asterisk stop — Arrêter
start-asterisk restart — Redémarrer
start-asterisk cli — Console interactive
start-asterisk reload — Recharger configs
start-asterisk status — État du système
start-asterisk backup — Sauvegarder configs
🔧 Fonctionnalités incluses
Test écho (extension 600)
Accès voicemail (*97 pour sa propre boîte, *98 pour une autre)
Salle de conférence (800)
Musique d'attente (601)
Gestion des cas BUSY/NOANSWER/UNAVAILABLE
Sauvegardes automatiques avant modification
Téléchargez le script : install_asterisk_proot.sh
Utilisation
bash
# Rendre exécutable et lancer
chmod +x install_asterisk_proot.sh
bash install_asterisk_proot.sh
Le script vous guidera étape par étape avec des questions interactives pour configurer vos extensions ! 🎯
Give a readme for github
Modifier
Copier
Partager
Avatar
Kimi
Exécuter le code Python
Voici votre README complet et professionnel pour GitHub !
Téléchargez le README : README.md
📄 Résumé du README
Le README couvre tous les aspects essentiels pour un projet GitHub :
🏷️ Badges visuels
License MIT, version Asterisk, plateforme proot-distro/Termux
🚀 Quick Start
Installation proot-distro, téléchargement, exécution en 3 étapes
🎯 Session d'exemple complète
Sortie console réaliste montrant l'interaction avec les questions (nombre de nœuds, nom, mot de passe, PIN)
🛠️ Commandes start-asterisk
Tableau des 9 commandes disponibles (start, stop, restart, status, cli, reload, verify, fixperm, backup)
📁 Fichiers générés
Tableau des 5 fichiers de config avec leurs emplacements et rôles
📞 Codes de fonctionnalités
Echo test (600), MOH (601), Conférence (800), Voicemail (*97, *98)
🔧 Dépannage
4 scénarios courants avec solutions (démarrage, endpoints indisponibles, pas d'audio, permissions)
📝 Personnalisation
Comment ajouter des extensions, activer NAT, ajouter un trunk SIP
🏗️ Architecture
Diagramme ASCII montrant la stack complète
🤝 Contributing
Guide de contribution + liste d'idées (Web UI, Docker, TLS, WebRTC...)
Le README est prêt à être publié sur GitHub — remplacez simplement YOUR_USERNAME par votre nom d'utilisateur ! 🚀


Quota gratuit utilisé
Mettre à niveau
K2.6
Norme
README.md
Asterisk PBX Installer for proot-distro Ubuntu
https://opensource.org/licenses/MIT
https://www.asterisk.org/
https://github.com/termux/proot-distro
A complete, interactive bash script to install Asterisk PBX on proot-distro Ubuntu (Termux/Android) with automatic PJSIP/SIP detection, multi-node configuration, voicemail setup, and a reusable management wrapper.
✨ Features
🔍 Auto-detects whether your Asterisk uses pjsip.conf (modern) or sip.conf (legacy)
📦 One-command install — dependencies, Asterisk, codecs, and sound files
🎤 Interactive node setup — asks for number of extensions, then username/password/PIN per node
📝 Generates 3 essential config files: pjsip.conf, extensions.conf, voicemail.conf
🚀 Reusable start-asterisk command — start, stop, reload, CLI, backup, status
🛡️ Automatic backups before overwriting any existing configuration
📱 Designed for proot-distro on Android/Termux environments
📋 Requirements
Feuilles de calcul
Requirement	Details
OS	Ubuntu (via proot-distro)
Shell	Bash
Privileges	Root or sudo access
Network	Internet connection for package installation
Install proot-distro (if not already)
bash
# In Termux
pkg install proot-distro
proot-distro install ubuntu
proot-distro login ubuntu
🚀 Quick Start
1. Download the script
bash
curl -O https://raw.githubusercontent.com/YOUR_USERNAME/asterisk-proot-installer/main/install_asterisk_proot.sh
# or
wget https://raw.githubusercontent.com/YOUR_USERNAME/asterisk-proot-installer/main/install_asterisk_proot.sh
2. Make it executable
bash
chmod +x install_asterisk_proot.sh
3. Run the installer
bash
bash install_asterisk_proot.sh
The script will interactively guide you through:
Environment detection (proot-distro Ubuntu check)
Asterisk & dependency installation
SIP driver detection (PJSIP vs legacy SIP)
Number of extensions to create
Per-extension configuration (extension number, display name, SIP password, voicemail PIN)
🎯 Example Session
plain
╔══════════════════════════════════════════════════════════════════════╗
║           Asterisk PBX Installer for proot-distro Ubuntu             ║
║         PJSIP Configuration | Voicemail | Extensions                 ║
╚══════════════════════════════════════════════════════════════════════╝

[INFO] Checking environment...
[OK] Detected proot-distro environment
[OK] Detected Ubuntu: Ubuntu 22.04.4 LTS

Install Asterisk and dependencies? [Y/n]: y
[INFO] Installing Asterisk and dependencies...
...

[INFO] Detecting Asterisk SIP configuration type...
[OK] PJSIP configuration detected (pjsip.conf exists)

══════════════════════════════════════════════════════════════════════
                    Node Configuration
══════════════════════════════════════════════════════════════════════

How many SIP nodes (extensions) do you want to configure? [1-50]: 3

--- Node 1 of 3 ---
Extension number for node 1 [1000-9999]: 1001
Display name for extension 1001 [User 1001]: Alice
SIP password for extension 1001 [secret1001]: alice123
Voicemail PIN for extension 1001 [1001]: 1234
[OK] Node 1 configured: Extension 1001 (Alice)

--- Node 2 of 3 ---
Extension number for node 2 [1000-9999]: 1002
Display name for extension 1002 [User 1002]: Bob
SIP password for extension 1002 [secret1002]: bob456
Voicemail PIN for extension 1002 [1002]: 5678
[OK] Node 2 configured: Extension 1002 (Bob)

--- Node 3 of 3 ---
Extension number for node 3 [1000-9999]: 1003
Display name for extension 1003 [User 1003]: Carol
SIP password for extension 1003 [secret1003]: carol789
Voicemail PIN for extension 1003 [1003]: 9012
[OK] Node 3 configured: Extension 1003 (Carol)

✓ All 3 nodes configured

Backup existing configuration files? [Y/n]: y
[INFO] Creating backup directory: /etc/asterisk/backups/20260721_175200
[OK] Backed up pjsip.conf
[OK] Backed up extensions.conf
[OK] Backed up voicemail.conf

══════════════════════════════════════════════════════════════════════
                    Generating Configuration Files
══════════════════════════════════════════════════════════════════════

[INFO] Generating pjsip.conf...
[OK] pjsip.conf generated with 3 endpoints
[INFO] Generating extensions.conf...
[OK] extensions.conf generated with dialplan for 3 extensions
[INFO] Generating voicemail.conf...
[OK] voicemail.conf generated with 3 mailboxes

Start Asterisk now? [Y/n]: y
[INFO] Starting Asterisk...
[OK] Asterisk started via systemd

══════════════════════════════════════════════════════════════════════
                    Configuration Summary
══════════════════════════════════════════════════════════════════════

SIP Driver: PJSIP (pjsip.conf)
Nodes configured: 3

Extension Details:
─────────────────────────────────────────────────────────────────────
Extension  Name                 SIP Password         VM PIN
─────────────────────────────────────────────────────────────────────
1001       Alice                alice123             1234
1002       Bob                  bob456               5678
1003       Carol                carol789             9012
─────────────────────────────────────────────────────────────────────

Asterisk Status: Running

PJSIP Endpoints:
 Endpoint:  <Endpoint/CID...>                            <State...>  <Channels.>
    1001                                                  Unavailable
    1002                                                  Unavailable
    1003                                                  Unavailable

Voicemail Users:
    default          1001               Alice
    default          1002               Bob
    default          1003               Carol

══════════════════════════════════════════════════════════════════════
                    Useful Commands
══════════════════════════════════════════════════════════════════════
  Connect to CLI:     asterisk -rvvv
  Reload PJSIP:       asterisk -rx 'pjsip reload'
  Reload Dialplan:   asterisk -rx 'dialplan reload'
  Show Endpoints:    asterisk -rx 'pjsip show endpoints'
  Echo Test:         Dial 600 from any registered phone
  Voicemail Access:  Dial *97 from any registered phone
══════════════════════════════════════════════════════════════════════

[OK] Reusable start script created: /usr/local/bin/start-asterisk

══════════════════════════════════════════════════════════════════════
                    Installation Complete!
══════════════════════════════════════════════════════════════════════

Next Steps:
  1. Configure your SIP phones with the extension details above
  2. Test with echo test: Dial 600
  3. Check voicemail: Dial *97
  4. Use start-asterisk cli to connect to the Asterisk console
  5. Use start-asterisk status to check system status
🛠️ start-asterisk Commands
After installation, use the start-asterisk wrapper for daily management:
bash
start-asterisk start      # Start Asterisk daemon
start-asterisk stop       # Stop Asterisk daemon
start-asterisk restart    # Restart Asterisk
start-asterisk status     # Show running status, endpoints, channels
start-asterisk cli        # Connect to interactive Asterisk console
start-asterisk reload     # Reload all configurations (PJSIP, dialplan, voicemail)
start-asterisk verify     # Check if all essential config files exist
start-asterisk fixperm    # Fix file ownership and permissions
start-asterisk backup     # Backup current configs to /etc/asterisk/backups/
start-asterisk help       # Show all available commands
📁 Generated Files
Feuilles de calcul
File	Location	Purpose
pjsip.conf	/etc/asterisk/pjsip.conf	PJSIP endpoints, transports, authentication
sip.conf	/etc/asterisk/sip.conf	Legacy SIP peers (fallback mode)
extensions.conf	/etc/asterisk/extensions.conf	Dialplan with call routing, voicemail, features
voicemail.conf	/etc/asterisk/voicemail.conf	Voicemail boxes with PINs
modules.conf	/etc/asterisk/modules.conf	Module loading (PJSIP enforcement)
Backups	/etc/asterisk/backups/YYYYMMDD_HHMMSS/	Timestamped backups before modification
📞 Built-in Feature Codes
Feuilles de calcul
Code	Feature	Description
600	Echo Test	Test audio path and latency
601	Music on Hold	Test MOH stream
800	Conference Room	Join conference bridge
*97	Voicemail (own)	Access your voicemail box
*98	Voicemail (other)	Access another mailbox
🔧 Configuration Details
PJSIP Endpoints (per node)
Each extension gets:
Endpoint: SIP registration settings, caller ID, codecs (ulaw/alaw/opus)
Auth: Username/password authentication
AOR: Address of Record with max 5 contacts, qualify every 60s
Identify: Endpoint identification (optional subnet matching)
Dialplan Features
Extension-to-extension calling with voicemail fallback
Busy/NoAnswer/Unavailable handling
Timeout and invalid extension handlers
Incoming context ready for trunk configuration
Voicemail
WAV/GSM format support
300-second max message length
100 max messages per box
Caller ID and envelope announcements
Review before saving enabled
🐛 Troubleshooting
Asterisk won't start
bash
start-asterisk fixperm    # Fix ownership/permissions
start-asterisk start      # Try starting again
asterisk -cvvv            # Start in foreground with verbose logging
PJSIP endpoints show "Unavailable"
Ensure SIP phones are configured with the correct server IP
Check firewall: UDP port 5060 must be open
Verify credentials match pjsip.conf (or sip.conf)
No audio on calls
Check RTP ports (default 10000-20000) are not blocked
Verify codec negotiation (ulaw/alaw configured)
If behind NAT, uncomment NAT settings in pjsip.conf
Permission denied errors
bash
start-asterisk fixperm
# Or manually:
sudo chown -R asterisk:asterisk /etc/asterisk /var/lib/asterisk /var/log/asterisk /var/spool/asterisk
Restore from backup
bash
sudo cp /etc/asterisk/backups/20260721_175200/*.conf /etc/asterisk/
start-asterisk reload
📝 Customization
Adding more extensions later
Edit /etc/asterisk/pjsip.conf and add:
ini
[1004](endpoint-template)
auth=auth-1004
aors=aor-1004
callerid="New User" <1004>
mailboxes=1004@default

[auth-1004](auth-template)
username=1004
password=yourpassword

[aor-1004](aor-template)
contact=sip:1004@localhost:5060
Then reload:
bash
start-asterisk reload
Enabling NAT (for mobile/WiFi)
Uncomment in /etc/asterisk/pjsip.conf:
ini
[endpoint-template](!)
; ...
rtp_symmetric=yes
force_rport=yes
rewrite_contact=yes
Adding a SIP trunk
Add to pjsip.conf:
ini
[my-trunk]
type=registration
transport=transport-udp
outbound_auth=my-trunk-auth
server_uri=sip:provider.com
client_uri=sip:myaccount@provider.com

[my-trunk-auth]
type=auth
auth_type=userpass
username=myaccount
password=mypassword
Update extensions.conf:
ini
[incoming]
exten => _X.,1,Dial(PJSIP/1001&PJSIP/1002,30,tT)
🏗️ Architecture
plain
┌─────────────────────────────────────────┐
│         SIP Phones / Softphones         │
│    (1001, 1002, 1003...)               │
└─────────────┬───────────────────────────┘
              │ UDP 5060
┌─────────────▼───────────────────────────┐
│         Asterisk PBX                  │
│  ┌──────────┐  ┌──────────────┐     │
│  │ PJSIP    │  │ Dialplan     │     │
│  │ Driver   │──│ (extensions) │     │
│  └──────────┘  └──────────────┘     │
│  ┌──────────┐  ┌──────────────┐     │
│  │ Voicemail│  │ Conference   │     │
│  │ App      │  │ Bridge       │     │
│  └──────────┘  └──────────────┘     │
└─────────────────────────────────────────┘
              │
┌─────────────▼───────────────────────────┐
│         start-asterisk wrapper        │
│  (start | stop | reload | cli | ...)  │
└─────────────────────────────────────────┘
🤝 Contributing
Contributions are welcome! Please feel free to submit a Pull Request.
Fork the repository
Create your feature branch (git checkout -b feature/AmazingFeature)
Commit your changes (git commit -m 'Add some AmazingFeature')
Push to the branch (git push origin feature/AmazingFeature)
Open a Pull Request
Ideas for contributions
[ ] Web-based configuration UI
[ ] Docker/container support
[ ] TLS/SRTP encryption setup
[ ] Auto-provisioning for popular IP phones
[ ] WebRTC/WebSocket support
[ ] Multi-tenant configuration
[ ] Integration with external databases (MySQL/PostgreSQL)
📜 License
Distributed under the MIT License. See LICENSE for more information.
🙏 Acknowledgments
Asterisk Project — The world's most popular open source PBX
proot-distro — Linux distribution installation for Termux
Termux — Android terminal emulator and Linux environment
📧 Support
🐛 Bug Reports: Open an Issue
💡 Feature Requests: Open an Issue
📖 Documentation: This README and inline script comments
⭐ Star this repo if it helped you set up Asterisk on your mobile device!
