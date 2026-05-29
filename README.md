# Splunk4DFIR — Documentation

## 📌 What is this?

`splunk4DFIR_run.sh` is an **automated Docker container management script** designed for rapid deployment of a **Splunk** environment specialized for **Digital Forensics & Incident Response (DFIR)** investigations.

The script automates:
- Building a Docker image with a pre-configured Splunk instance
- Starting, stopping and deleting independent Splunk containers
- Installing DFIR-specific tools and lookup tables
- Applying configuration limits (100GB upload, timeouts, etc.)

---

## 🧰 What is it used for?

The tool is designed for **forensic analysts, SOC analysts and incident responders** who want a quickly operational Splunk environment with:

| Component | Description |
|---|---|
| **evtx2splunk** | Parse Windows Event Log files (.evtx) directly into Splunk |
| **ThreatHunting-Keywords** | CSV lookup table with threat hunting keywords |
| **LOLDrivers** | Database of known vulnerable/malicious drivers |
| **Suspicious HTTP User Agents** | Lookup of suspicious User-Agent strings |
| **Sankey Diagram** | Network flow visualization in Splunk |
| **Hayabusa** | Integration with Hayabusa for Windows Event Log analysis |

---

## ⚙️ System Requirements

- **OS:** Linux (Ubuntu/Debian/RHEL/Rocky)
- **Docker:** Installed and running (`docker --version`)
- **Free RAM:** minimum 4GB (recommended 8GB+)
- **Free disk space:** 20GB+
- **Network:** Internet access for downloading resources on first run

---

## 🚀 How to use the script?

### 1. Preparation

```bash
# Clone or download the project
git clone <repository-url>
cd <project-folder>

# Make the script executable
chmod +x splunk4DFIR_run.sh
```

### 2. Available commands

```bash
./splunk4DFIR_run.sh --start      # Launch the interactive menu
./splunk4DFIR_run.sh --rm         # Launch the container deletion manager
./splunk4DFIR_run.sh --remove     # Same as --rm
./splunk4DFIR_run.sh --help       # Display the help menu
```

---

## 📋 Step by step: First run

```bash
./splunk4DFIR_run.sh --start
```

1. Script automatically detects the machine's IP address
2. Generates a new `Dockerfile` with all configurations
3. Builds the Docker image `splunk4dfir:latest`
4. Prompts for a **container name** (default: `splunk4dfir`)
5. Downloads the **Sankey Diagram** visualization (if missing)
6. Starts the container and waits for healthy initialization (~2-3 minutes)
7. Applies configuration limits
8. Displays **access credentials**

---

## 🔐 Default Access Credentials

| Field | Value |
|---|---|
| **URL** | `http://<IP>:8000` |
| **Username** | `admin` |
| **Password** | `changeme` |
| **API Port** | `8089` |

> ⚠️ **Security:** Change the password immediately after logging in for production environments!

---

## 📂 Directory Structure

```
project-root/
├── splunk4DFIR_run.sh          # Main script
├── Dockerfile                  # Auto-generated at startup
├── Splunk4DFIR/                # Splunk application (must be present)
│   ├── bin/
│   ├── lookups/
│   └── ...
├── containers/
│   └── <container-name>/
│       └── artifacts/          # Mounted directory for forensic artifacts
└── resources/
    └── sankey-diagram-custom-visualization_130.tgz
```

---

## 📦 Uploading Artifacts

All forensic files (`.evtx`, `.csv`, logs, etc.) should be placed in:

```
./containers/<container-name>/artifacts/
```

This directory is mounted inside the container as `/mnt/artifacts`.

---

## 🗑️ Deleting a Container

```bash
./splunk4DFIR_run.sh --rm
```

- Displays a list of all Splunk4DFIR containers
- Asks for confirmation before deletion
- Deletes the container **and** the host data directory

---

## 🔧 Applied Configurations

| Parameter | Value | Description |
|---|---|---|
| `max_upload_size` | 102400 MB (100GB) | Maximum upload size |
| `max_content_length` | 107374182400 bytes | Maximum content length |
| `splunkdConnectionTimeout` | 86400 sec (24h) | Splunk daemon connection timeout |
| `connectionTimeout` | 86400 sec (24h) | Connection timeout |
| `search_index` | `*` | Search all indexes by default |

---

## ❗ Common Issue: Port Conflict

If port `8000` is already in use by another container, the script will offer to stop it automatically.

---

## 📝 License & Notes

- Based on the official Docker image `splunk/splunk:9.2.1`
- Designed for **isolated forensic labs** — not for production environments
- The default password `changeme` must be changed before deployment

---

## 🤝 Acknowledgments

Special thanks to [@stoykovstoyk](https://github.com/stoykovstoyk) for providing the initial project template and contributing to the development and finalization of this project.

## 👥 Contributions

This project was developed with contributions and support from [@stoykovstoyk](https://github.com/stoykovstoyk), who helped shape the final implementation and project structure.
