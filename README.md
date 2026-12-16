# PuffinWatch downloads

See what your AI coding tools cost, and when you'll hit the limit, before it happens.

This repository holds the release downloads (binaries and install scripts). The program's source is open (Apache-2.0): [github.com/Georgesarkis/puffinwatch-engine](https://github.com/Georgesarkis/puffinwatch-engine). The website, server and phone app stay closed.

Downloads are signed. The install scripts check the signature of `SHA256SUMS` and then the checksum of the file, and refuse to install if either is wrong.

These are the same lines you get after signing in at [puffinwatch.bytepuffin.com](https://puffinwatch.bytepuffin.com). They install PuffinWatch and link the computer to your account.

**Windows** (PowerShell):

```powershell
$env:PUFFINWATCH_SERVER='https://puffinwatch.bytepuffin.com'; irm https://github.com/Georgesarkis/puffinwatch-releases/releases/latest/download/install.ps1 | iex
```

**Linux and macOS:**

```bash
curl -fsSL https://github.com/Georgesarkis/puffinwatch-releases/releases/latest/download/install.sh | sh -s -- --server https://puffinwatch.bytepuffin.com
```

Only model names, timestamps and token counts are read. Prompts, code and file paths never are.

What changed in each version: [releases/](releases/).
