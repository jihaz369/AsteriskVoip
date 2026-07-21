# 📞 Asterisk PBX Installer for proot-distro Ubuntu

![Platform](https://img.shields.io/badge/Platform-Termux%20%7C%20proot--distro-blue)
![Ubuntu](https://img.shields.io/badge/Ubuntu-22.04%2B-orange)
![Asterisk](https://img.shields.io/badge/Asterisk-20%2B-green)
![License](https://img.shields.io/badge/License-MIT-yellow)

A complete interactive Bash installer for **Asterisk PBX** on **Termux + proot-distro Ubuntu**.

The installer automatically detects whether Asterisk uses **PJSIP** or **Legacy SIP**, installs all required packages, creates a complete PBX configuration, and generates a reusable management command.

---

# ✨ Features

- ✅ Automatic Asterisk installation
- ✅ Detects **PJSIP** or **SIP** configuration
- ✅ Interactive extension creation
- ✅ Generates:
  - `pjsip.conf`
  - `extensions.conf`
  - `voicemail.conf`
- ✅ Automatic configuration backup
- ✅ Voicemail support
- ✅ Echo test
- ✅ Conference room
- ✅ Music on Hold
- ✅ Reusable `start-asterisk` management script
- ✅ Designed specifically for **Termux + proot-distro Ubuntu**

---

# 📋 Requirements

| Requirement | Version |
|------------|---------|
| Termux | Latest |
| proot-distro | Latest |
| Ubuntu | 22.04+ |
| Bash | 5+ |
| Internet | Required |

---

# 🚀 Quick Start

## Install proot-distro

```bash
pkg update
pkg install proot-distro
proot-distro install ubuntu
proot-distro login ubuntu
```

---

## Download installer

```bash
curl -LO https://raw.githubusercontent.com/YOUR_USERNAME/REPOSITORY/main/install_asterisk_proot.sh
```

or

```bash
wget https://raw.githubusercontent.com/YOUR_USERNAME/REPOSITORY/main/install_asterisk_proot.sh
```

---

## Make executable

```bash
chmod +x install_asterisk_proot.sh
```

---

## Run installer

```bash
bash install_asterisk_proot.sh
```

---

# 📦 What the installer does

The script will automatically:

1. Detect Ubuntu environment
2. Install Asterisk
3. Install dependencies
4. Detect SIP driver
5. Ask for number of extensions
6. Configure each extension
7. Generate configuration files
8. Backup existing configuration
9. Start Asterisk
10. Create reusable management command

---

# 📞 Interactive Configuration

For every SIP extension the installer asks:

- Extension Number
- Display Name
- SIP Password
- Voicemail PIN

Example

```
Extension : 1001
Name      : Alice
Password  : alice123
PIN       : 1234
```

---

# 📁 Generated Files

| File | Purpose |
|------|---------|
| pjsip.conf | SIP endpoints |
| sip.conf | Legacy SIP (optional) |
| extensions.conf | Dialplan |
| voicemail.conf | Mailboxes |
| modules.conf | Module loading |

Backups are stored in:

```
/etc/asterisk/backups/
```

---

# 🛠 start-asterisk Commands

After installation:

```bash
start-asterisk start
start-asterisk stop
start-asterisk restart
start-asterisk reload
start-asterisk status
start-asterisk cli
start-asterisk verify
start-asterisk backup
start-asterisk fixperm
start-asterisk help
```

---

# 📞 Feature Codes

| Code | Function |
|------|----------|
| 600 | Echo Test |
| 601 | Music on Hold |
| 800 | Conference |
| *97 | Own Voicemail |
| *98 | Other Mailbox |

---

# 📂 Project Structure

```
.
├── install_asterisk_proot.sh
├── README.md
├── LICENSE
└── examples/
```

---

# 🔧 Configuration

Each SIP extension automatically receives:

- Endpoint
- Authentication
- AOR
- Caller ID
- Voicemail
- Codec configuration
- Dialplan entry

---

# 🏗 Architecture

```
Softphones
      │
      ▼
+--------------------+
|     Asterisk PBX   |
|--------------------|
|  PJSIP / SIP       |
|  Dialplan          |
|  Voicemail         |
|  Conference        |
+--------------------+
      │
      ▼
start-asterisk
```

---

# 🐛 Troubleshooting

## Asterisk won't start

```bash
start-asterisk fixperm
start-asterisk start
```

---

## View logs

```bash
asterisk -rvvvvv
```

---

## Reload configuration

```bash
start-asterisk reload
```

---

## Show endpoints

```bash
asterisk -rx "pjsip show endpoints"
```

---

# 🔄 Restore Backup

```bash
cp /etc/asterisk/backups/<DATE>/*.conf /etc/asterisk/
start-asterisk reload
```

---

# 📝 Future Improvements

- [ ] Docker support
- [ ] Web UI
- [ ] TLS / SRTP
- [ ] WebRTC
- [ ] Auto Provisioning
- [ ] MySQL integration
- [ ] PostgreSQL integration
- [ ] Multi-tenant support

---

# 🤝 Contributing

Pull requests are welcome.

1. Fork the repository

2. Create a feature branch

```bash
git checkout -b feature/new-feature
```

3. Commit

```bash
git commit -m "Add new feature"
```

4. Push

```bash
git push origin feature/new-feature
```

5. Open a Pull Request

---

# 📄 License

MIT License

---

# ❤️ Credits

- Asterisk Project
- Termux
- proot-distro
- Open Source Community

---

⭐ If this project helps you, please consider giving it a **Star**.
