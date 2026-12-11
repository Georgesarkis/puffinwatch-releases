# PuffinWatch downloads

See what your AI coding tools cost, and when you'll hit the limit, before it happens.

This repository only holds release downloads (binaries and install scripts). The source is private.

**Windows** (PowerShell):

```powershell
irm https://github.com/Georgesarkis/puffinwatch-releases/releases/latest/download/install.ps1 | iex
```

**Linux and macOS:**

```bash
curl -fsSL https://github.com/Georgesarkis/puffinwatch-releases/releases/latest/download/install.sh | sh
```

Only model names, timestamps and token counts are read. Prompts, code and file paths never are.

What changed in each version: [releases/](releases/).
