# SSHP - SSH PAM Connection Wrapper

## Overview

**SSHP** (SSH PAM) is a Bash wrapper script designed to streamline and automate SSH connections through PAM CyberArk jump hosts. Built for system administrators who regularly access multiple UNIX/Linux systems, it eliminates repetitive authentication steps, automatically configures your preferred shell environment on target systems, and **captures complete session logs for audit and compliance purposes**.

This script was created to solve the daily pain points of enterprise system administration where:
- Manual SSH connections through jump hosts are tedious and time-consuming
- Entering connection reasons for compliance is repetitive
- Each login requires reconfiguring your shell environment (aliases, PS1, functions)
- Session logging for audit purposes needs to be managed manually
- Different system types (AIX, Linux, VIOS) require different handling

**SSHP automates all of this**, making your workflow faster and more consistent while maintaining a complete audit trail.

---

## Why SSHP?

### The Problem
In enterprise environments with PAM CyberArk or similar jump host solutions:
1. **Multiple Authentication Steps**: SSH key → Jump Host → Connection Reason → Target System
2. **No Persistent Environment**: Your carefully crafted aliases and functions don't follow you
3. **Manual Logging**: Compliance requires session logs but creating them is tedious
4. **System Type Variations**: VIOS needs `oem_setup_env`, Linux differs from AIX, etc.
5. **Repetitive Work**: Typing the same connection reasons and commands hundreds of times

### The Solution
SSHP runs on your **local laptop/workstation** and:
- ✅ Automates the entire PAM authentication flow (SSH key or PIN+TOKEN)
- ✅ Auto-detects system types and applies appropriate configurations
- ✅ Sources your custom environment files on target systems after connection
- ✅ Creates organized session logs automatically (compliance-ready)
- ✅ Handles connection reasons (can be pre-configured or prompted)
- ✅ Supports privilege escalation (`sudo su -`) with bash shell activation
- ✅ Validates custom config files using SHA512 checksums for security

---

## Features

- 🔑 **Dual Authentication**: SSH key (default) or PIN+TOKEN fallback
- 🎯 **Smart System Detection**: Auto-identifies AIX, Linux, VIOS, HMC, RMC hosts
- 🛠️ **Custom Environment Loading**: Automatically sources your config files on target systems
- 📝 **Automatic Logging**: Hierarchical daily logs (Year/Month/Day/session.log)
- 🔒 **Security Validation**: SHA512 checksum verification for custom configs
- 🌐 **Proxy Support**: Configurable SOCKS proxy for Linux systems (tsocks)
- ⚡ **Fast Workflow**: One command to connect, authenticate, and configure
- 🔍 **Debug Mode**: Test connection strings without actually connecting
- 📋 **Comprehensive Validation**: Pre-flight checks for binaries, shell version, SSH keys

---

## How It Works

```
┌──────────────┐    ┌────────────────────┐    ┌─────────────────┐
│ Your Laptop  │───▶│  PAM Jump Host     │───▶│ Target System   │
│   (sshp.sh)  │    │  (CyberArk)        │    │  (AIX/Linux)    │
└──────────────┘    └────────────────────┘    └─────────────────┘
       │                     │                          │
       │  1. SSH with Key    │                          │
       ├────────────────────▶│                          │
       │                     │                          │
       │  2. Connection      │                          │
       │     Reason          │                          │
       ├────────────────────▶│                          │
       │                     │  3. Connect to Target    │
       │                     ├─────────────────────────▶│
       │                     │                          │
       │                     │  4. Sudo to Root         │
       │                     │     + Activate Bash      │
       │                     ├─────────────────────────▶│
       │                     │                          │
       │                     │  5. Source Custom Config │
       │                     │     (with checksum)      │
       │                     ├─────────────────────────▶│
       │                     │                          │
       │◀────────────────────┴──────────────────────────│
       │        Interactive Shell Ready                 │
       │        (with your environment)                 │
```

---

## Usage

```bash
./sshp.sh [options] <system_name> [CONN_REASON] [TOKEN]
```

### Options

| Option | Description |
|--------|-------------|
| `-3` | Use alternate PAM user (pamuser02) |
| `-u <user>` | Specify custom PAM user |
| `-k` | Force SSH key authentication |
| `-p` | Force PIN+TOKEN authentication |
| `-d` | Debug mode: print connection details without connecting |
| `-c` | Skip custom config loading on target |
| `-h` | Show help and exit |

### Arguments

- **`<system_name>`**: **(Required)** Target system hostname
- **`CONN_REASON`**: *(Optional)* Connection reason for compliance logging
- **`TOKEN`**: *(Optional)* 6-digit token (only for PIN+TOKEN auth)

### Examples

```bash
# Connect to a Linux server (auto-auth with SSH key, pre-configured reason)
./sshp.sh linux-server-01

# Connect with custom connection reason
./sshp.sh aix-prod-02 "Investigating disk space issue"

# Connect using alternate PAM user
./sshp.sh -3 vios-host-01

# Debug mode - see what would be executed
./sshp.sh -d test-system

# Skip custom config loading
./sshp.sh -c minimal-system

# Use PIN+TOKEN authentication (will prompt for token)
./sshp.sh -p legacy-system "Emergency maintenance"
```

---

## Installation & Setup

### 1. Prerequisites

**Required Binaries:**
- Bash ≥ 4.0
- `expect` (for SSH automation)
- `tee`, `timeout`, `realpath`, `column`
- `tsocks` or similar SOCKS proxy (for Linux clients)

**Install on Linux:**
```bash
# Debian/Ubuntu
sudo apt-get install expect tsocks

# RHEL/CentOS
sudo yum install expect tsocks
```

### 2. Configuration

Edit the **Configuration Section** at the top of `sshp.sh`:

```bash
# --- User Authentication Settings ---
USR_521="your_username"                   # Your PAM user ID
export AUTH_METHOD="KEY"                   # KEY or PASS
SSH_KEY_PATH="${HOME}/.ssh/pam_key"       # Path to your PAM SSH key
SSH_KEY_TTL="360"                          # Key age limit (6 hours)

# --- PAM CyberArk Settings ---
export CONN_REASON="System maintenance"    # Default reason (or comment out)
PAM_USR="pamuser01"                        # Default PAM account
PAM_DOM="pam.example.com"                 # Your PAM jump host domain

# --- Custom Configuration Files ---
export CUST_CONF="yes"                                        # Enable custom configs
export CUST_PATH_NIX="/path/to/custom_conf_unix"             # Unix/Linux config
export CUST_PATH_NIX_CHKSUM="<sha512sum_here>"               # Config checksum
export CUST_PATH_VIOS="/path/to/custom_conf_vios"            # VIOS config
export CUST_PATH_VIOS_CHKSUM="<sha512sum_here>"              # Config checksum
```

### 3. Generate SSH Key

```bash
# Generate SSH key for PAM authentication
ssh-keygen -t rsa -b 4096 -f ~/.ssh/pam_key -C "PAM key for $(whoami)"

# Register key with PAM (follow your organization's process)
```

### 4. Create Custom Config Files

**Example Unix/Linux Config** (`custom_conf_unix`):
```bash
# Custom aliases
alias ll='ls -lah --color=auto'
alias grep='grep --color=auto'
alias ports='netstat -tulpn'

# Custom PS1 with colors
export PS1='\[\e[1;32m\]\u@\h\[\e[0m\]:\[\e[1;34m\]\w\[\e[0m\]\$ '

# Useful functions
function find_large_files() {
    find "${1:-.}" -type f -size +100M -exec ls -lh {} \;
}

# History settings
export HISTSIZE=10000
export HISTFILESIZE=20000
export HISTTIMEFORMAT="%F %T "
```

**Example VIOS Config** (`custom_conf_vios`):
```bash
# VIOS-specific aliases
alias vios='ioscli'
alias lsdev='ioscli lsdev -virtual'
alias errpt='ioscli errpt'

# Custom PS1
export PS1='[\u@\h:\w]$ '
```

**Generate Checksums:**
```bash
sha512sum custom_conf_unix
sha512sum custom_conf_vios
# Copy output to CUST_PATH_*_CHKSUM variables in script
```

---

## Custom Configuration

### System Type Detection

SSHP automatically detects system types based on hostname patterns:

| Pattern | System Type | Default User |
|---------|-------------|--------------|
| `vios.*v0[1-4]` | VIOS | pamuser02 |
| `hmc[0-9].*` | HMC | pamuser02 |
| `linux.*\|ubuntu.*\|rhel.*` | LINUX | pamuser01 |
| *other* | AIX | pamuser01 |

**Customize patterns** in the `set_user_and_host_based_on_ci()` function.

### Domain Selection

Customize domain mapping in `set_domain_based_on_ci()`:
```bash
case "${CI}" in
    sys1*|srv*|host*) DOMAIN="example.com" ;;
    *) DOMAIN="example.net" ;;
esac
```

---

## Logging & Auditability

SSHP automatically captures complete terminal session logs for **compliance and audit purposes**. Every command, output, and interaction during your SSH session is recorded with timestamps, providing a comprehensive audit trail for security reviews, troubleshooting, and regulatory compliance.

### Log Structure

Session logs are organized hierarchically by date for easy navigation and retention management:

```
$HOME/sshp-terminal-logs/
├── 2025/
│   ├── 11/
│   │   ├── 23/
│   │   │   ├── server01_23-November-2025_143022.log
│   │   │   ├── server02_23-November-2025_150134.log
│   │   │   └── vios-prod_23-November-2025_163045.log
│   │   ├── 24/
│   │   │   └── ...
│   ├── 12/
│   │   └── ...
```

**Naming Convention:** `<hostname>_<DD-Month-YYYY_HHMMSS>.log`

### Log Contents

Each session log contains a complete record of:

- ✅ **Full Terminal Transcript** - Every command entered and all output received
- ✅ **Authentication Events** - PAM login sequence and method used
- ✅ **Connection Metadata** - Timestamp, target system, user account
- ✅ **Custom Config Loading** - Success/failure of environment file sourcing
- ✅ **Checksum Validation** - Security verification results
- ✅ **Privilege Escalation** - Sudo commands and shell transitions
- ✅ **Session Duration** - Start and end times

### Audit Trail Benefits

📊 **Compliance Ready**
- Meets audit requirements for privileged access logging
- Provides non-repudiable evidence of administrative actions
- Satisfies regulatory frameworks (SOX, PCI-DSS, HIPAA, etc.)

🔍 **Troubleshooting**
- Review exactly what happened during incidents
- Replay command sequences for analysis
- Identify configuration changes and their timing

📈 **Activity Tracking**
- Monitor system access patterns
- Track who accessed what and when
- Generate usage reports for management

### Log Management

**Retention:** Logs persist indefinitely unless manually cleaned. Consider implementing automated retention policies based on your organization's requirements.

**Storage:** Default location is `$HOME/sshp-terminal-logs/` but can be configured via `ROOT_DIR_PATH` variable.

**Security:** Log files inherit your home directory permissions. Ensure appropriate file system permissions to prevent unauthorized access to audit logs.

---

## Security Features

### 🔐 SSH Key Age Validation
Keys older than `SSH_KEY_TTL` minutes are rejected (prevents using stale keys).

### 🔍 Config File Checksum Verification
Custom config files are validated against SHA512 checksums before sourcing - prevents tampering.

### 📝 Complete Audit Logging
All sessions are automatically logged with full transcripts and timestamps for compliance, security audits, and troubleshooting. Provides comprehensive audit trail for privileged access activities.

### 🚫 No Password Storage
PIN is never stored in logs; tokens are ephemeral and never written to disk.

---

## Troubleshooting

### "SSH key is older than X hours"
```bash
# Regenerate your PAM SSH key
ssh-keygen -t rsa -b 4096 -f ~/.ssh/pam_key
```

### "Checksums mismatched"
```bash
# Recalculate checksum
sha512sum /path/to/custom_conf_unix
# Update CUST_PATH_NIX_CHKSUM in script
```

### "Could not get sha512sum"
- Verify custom config path is accessible from target system
- Check file permissions
- Ensure `sha512sum` binary exists on target (AIX: `/opt/freeware/bin/sha512sum`)

### Connection hangs
- Use `-d` flag to debug connection string
- Verify PAM domain is reachable
- Check proxy configuration (Linux)

---

## Requirements

| Component | Minimum Version | Purpose |
|-----------|----------------|---------|
| Bash | 4.0+ | Associative arrays support |
| expect | Any | SSH automation |
| tsocks | Any | SOCKS proxy (Linux only) |
| SSH key | RSA 2048+ | PAM authentication |
| PAM access | Active | Jump host connectivity |

---

## Disclaimer

This script is provided **as-is** for educational and personal use. It was developed to solve specific workflow challenges in enterprise environments. 

**Important Notes:**
- Review and understand the code before using it in production environments
- Customize configuration variables (domains, hostnames, users) for your infrastructure
- Ensure compliance with your organization's security policies
- The author assumes no liability for any issues arising from the use of this script
- Always test in non-production environments first

**Security Considerations:**
- Protect log files containing session transcripts
- Secure SSH keys with appropriate permissions (chmod 600)
- Regularly rotate PAM credentials
- Review audit logs periodically for compliance

---

## Author

**George Vaideanu**  
Email: george@vaideanu.ro
