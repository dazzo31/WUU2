# Security Policy

## Supported Versions

Only the latest stable `v1.3.x` release line receives security fixes.

| Version | Supported |
| ------- | --------- |
| `v1.3.x` | Yes |
| `v1.2.x` | No |
| `< v1.2.0` / upstream forks | No |

## Reporting a Vulnerability

**Please do not report security vulnerabilities through public GitHub issues.**

Instead, report them privately using GitHub Security Advisories:

- [Report a vulnerability](https://github.com/dazzo31/WUU2/security/advisories/new)

Please include:

1. A clear description of the vulnerability and potential impact.
2. Steps to reproduce (PowerShell version, Windows OS version, target configuration).
3. Any relevant logs with hostnames, domains, usernames, and secrets redacted.

You can expect an initial acknowledgment within **5 business days**, followed by a coordinated remediation and disclosure timeline.

## Security Architecture & Operational Guidance

WUU2 is an administrative patch-management tool that performs privileged operations against remote Windows hosts. Operators should understand its security boundaries:

### 1. Elevation and Account Hygiene
- WUU2 requires an **elevated** Windows PowerShell 5.1 (`-STA`) host and administrative privileges on target computers.
- Run WUU2 from a hardened administrative workstation (PAW) using a dedicated privileged account rather than a daily-driver user account.

### 2. Remote Transport and Execution Model
- **Update checks** use DCOM/WMI (`New-CimSession -Protocol DCOM`) and do not require WinRM or SMB admin shares.
- **Download and install** run `Scripts\Download-Patches.ps1` and `Scripts\Install-Patches.ps1` on the target host via a temporary **`SYSTEM` scheduled task** created over WMI/DCOM (PsExec has been removed). Progress is reported through `HKLM\SOFTWARE\WUU2\Jobs`, and the temporary task is removed upon completion.
- **Optional service actions** (Start/Stop/Restart `wuauserv` and RPC auto-recovery) use PowerShell remoting (`Invoke-Command` / WinRM).
- Restrict DCOM/WMI and WinRM firewall rules to authorized management subnets.

### 3. Credentials and Operator Data
- Custom remote credentials are handled as `[pscredential]` / `SecureString` end-to-end and cached only in memory for the active session.
- Saved computer lists (`ComputerList.config`) are encrypted with a password-derived AES key and are excluded from Git (`.gitignore`) and release packages (`Scripts\Package-WUU2.ps1` enforces a fail-closed leak guard).
- **Never commit** `ComputerList.config`, debug logs, or internal host inventories to a repository or attach them unredacted to public issues.

### 4. Debug Logging
- Debug logging defaults to **disabled** (`EnableDebugLogging = $false` in `src\Wuu.Configuration.psm1`) and can be enabled per run via `WUU_DEBUG=1`.
- Logs are written to `%TEMP%\WUU_Debug_*.log` (never inside cloud-synced repository folders). Always sanitize hostnames and environment details before sharing logs.
