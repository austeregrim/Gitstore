<p align="center">
  <img src="assets/icons/gitstore_icon.png" alt="Gitstore" width="112" />
</p>

# Gitstore

**Browse, install, verify, and update apps directly from self-hosted Gitea, Forgejo, GitHub, and GitLab — on Android and Linux.**

Gitstore is a Material 3 Flutter app store built for homelabbers and developers who publish releases on Git hosts instead of traditional app stores. Add any number of sources (your private LAN Gitea server, a Codeberg profile, a GitHub user page, or a GitLab group), and Gitstore finds packages that match your exact device, verifies SHA-256 checksums, shows release notes and READMEs, and tracks updates and rollbacks.

---

## Screenshots

| Explore (Android) | Install & Release Notes (Android) | Add Source (Smart URL Paste) |
| :---: | :---: | :---: |
| <img src="docs/screenshots/explore_mobile.png" alt="Gitstore Explore screen on Android" width="240" /> | <img src="docs/screenshots/app_detail_release_notes.png" alt="Gitstore App Detail page with What's New release notes" width="240" /> | <img src="docs/screenshots/add_source_mobile.png" alt="Gitstore Add Source onboarding screen" width="240" /> |

<p align="center">
  <img src="docs/screenshots/explore_desktop.png" alt="Gitstore Explore screen on Linux desktop" width="820" />
  <br />
  <sub><em>Responsive Linux desktop layout with Material 3 NavigationRail</em></sub>
</p>

---

## Features

- **Multi-forge sources:** Watch multiple **Gitea / Forgejo** servers, **GitHub** user/org/repo pages, and **GitLab** servers/groups/users side by side.
- **Smart URL paste:** Paste a URL like `https://github.com/austeregrim` or `https://codeberg.org/alice` and tap **Apply** to auto-fill the provider, base URL, owner, and optional single repo.
- **Smart package matching:**
  - **Android:** Matches `.apk` files, preferring your primary ABI → secondary ABIs → universal APKs.
  - **Linux:** Rejects non-Linux/helper archives and prioritizes `.AppImage` → `.flatpak` → distro-native `.deb`/`.rpm` → raw ELF binaries → OS/arch-tagged archives (with automatic immutable OSTree / Bazzite handling).
- **Prominent release notes & full README:** Every app install page displays a **"What's new"** card with publish date, rendered Markdown (supporting dark/light themes, HTML `<img>` tags, and relative repo images), expandable long notes, lazy-loaded README, and per-version release notes in the **Versions** list.
- **Integrity verification:** Automatically checks downloads against `SHA256SUMS.txt` or `<asset>.sha256` whenever published and blocks install on mismatch.
- **Updates, rollback & self-update:** On-demand update checks with badge counts, pre-release opt-in per app, full version history for rollbacks, pre-installed Android app detection/manual linking, and Gitstore self-updates.
- **Private & homelab friendly:** Optional API tokens stored securely (Android KeyStore AES-GCM on Android; `chmod 600` `$XDG_CONFIG_HOME/gitstore/tokens.json` on Linux), cleartext LAN `http://` support with warning badges, optional per-server self-signed TLS, ETag caching (`304 Not Modified` saves GitHub API quota), and an offline SQLite cache.

---

## Quick Start

### 1. Install Gitstore
- **Android:** Download `Gitstore-<version>.apk` from your Gitea or GitHub Releases page and install it (allow "Install unknown apps" when prompted).
- **Linux (`x86_64`):** Download `Gitstore-<version>-linux-x86_64.AppImage`, make it executable, and run it:
  ```bash
  chmod +x Gitstore-*-linux-x86_64.AppImage
  ./Gitstore-*-linux-x86_64.AppImage
  ```

### 2. Add a Git Source
On first launch (or later under **Settings & Servers → Add**), paste or enter a source:

| Source Type | Example URL | Notes |
| :--- | :--- | :--- |
| Self-hosted Gitea / Forgejo | `http://wheatland:30008` | Scans visible repos; optional API token for private repos |
| Public Gitea / Forgejo user | `https://codeberg.org/username` | Auto-scopes to that owner so large servers stay fast |
| GitHub user or single repo | `https://github.com/austeregrim` | Uses ETag caching; optional PAT raises quota from 60 → 5,000/hr |
| GitLab group or self-hosted | `https://gitlab.com/mygroup` | Supports `gitlab.com` groups/users and self-hosted `/api/v4` |

### 3. Browse, Install & Update
- **Explore:** Shows repositories with a compatible package for your current OS/arch. Toggle **Show all repos** to see archived, empty, or other-OS repos.
- **App page:** Review **What's new** release notes, choose a specific package asset if multiple match, expand **README**, or pick an older release under **Versions**.
- **Installed:** Launch, update, or uninstall tracked apps. On Android, tap **Link installed app** (or accept a fuzzy-match suggestion) to track already sideloaded apps.
- **Updates:** Pull to refresh (on-demand only — no background daemon) and update individual apps or **Update All**.

---

## Optional `gitstore.json` Manifest

Gitstore works zero-config with any repository, and optionally reads a `gitstore.json` at the repo root to customize display metadata, package matching, or Android package ID auto-detection:

```json
{
  "name": "Gitstore",
  "summary": "Browse, install, verify, and update apps from self-hosted Gitea, Forgejo, GitHub, and GitLab",
  "icon": "assets/icons/gitstore_icon.png",
  "screenshots": [
    "docs/screenshots/explore_mobile.png",
    "docs/screenshots/app_detail_release_notes.png"
  ],
  "categories": ["Utilities", "System"],
  "android": {
    "packageId": "com.austeregrim.gitstore"
  },
  "linux": {
    "desktopName": "Gitstore",
    "executable": "gitstore",
    "categories": ["Utility", "System"]
  }
}
```

| Field | Purpose |
| :--- | :--- |
| `name`, `summary` | Override repository name and description |
| `icon`, `screenshots` | Relative repo paths or full URLs resolved for Gitea, GitHub, and GitLab |
| `android.packageId` | Auto-matches an already installed Android app |
| `android.assetPattern` / `linux.assetPattern` | Optional regex boost/override for matching release assets |
| `linux.executable`, `linux.desktopName`, `linux.categories` | Hint archive executable path and `.desktop` launcher metadata |

---

## Linux Package Formats & Install Locations

| Format | Install Behavior |
| :--- | :--- |
| `.AppImage` | User-space at `~/.local/share/gitstore/apps/<slug>/`, symlink in `~/.local/bin/<slug>`, `.desktop` in `~/.local/share/applications/` |
| Raw ELF binary (`.x86_64`, `.arm64`) | Verified ELF header, atomic swap in user-space + symlink + `.desktop` |
| `.tar.gz`, `.tgz`, `.tar.xz`, `.zip` | Extracted safely to user-space with automatic executable discovery (requires OS/arch token to ignore helper zips) |
| `.flatpak` | `flatpak install --user` |
| `.deb` | `pkexec apt-get install` (Debian/Ubuntu) |
| `.rpm` | `pkexec dnf install` or `pkexec rpm-ostree install` on immutable OSTree distros like Bazzite (shows reboot prompt) |

---

## Building from Source

Requires **Flutter 3.50+**, **Android SDK (API 36)** for Android builds, and `clang cmake ninja-build pkg-config libgtk-3-dev liblzma-dev libsqlite3-dev` for Linux desktop builds.

```bash
flutter pub get
flutter analyze
flutter test

# Android release APK
flutter build apk --release

# Linux release bundle & AppImage
flutter build linux --release
./scripts/package_linux_appimage.sh 0.2.2 build/linux/x64/release/bundle release
```

To sign release APKs, provide `ANDROID_KEYSTORE_PATH`, `ANDROID_KEYSTORE_USER`, `ANDROID_KEYSTORE_PASSWORD`, and `ANDROID_KEY_PASSWORD` in the build environment.

---

## License

Source code is hosted on [GitHub](https://github.com/austeregrim/Gitstore) and mirrored from self-hosted Gitea, with automated Android APK and Linux AppImage builds on every tagged release.
