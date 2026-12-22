# Security

## Report a vulnerability

Please do not open a public issue. Use **Report a vulnerability** on the repository's *Security* tab, which starts a private conversation with the maintainers.

Only the latest release gets fixes.

## What Tare can do

- It runs with the rights of the person who uses it. It has no privileged helper and never asks for a password.
- It makes no network connections.
- It is not sandboxed, because a sandboxed app cannot see other processes.
- It runs `/bin/ps`, which comes with macOS, to learn the CPU and memory use of processes that belong to other users.
- It sends a signal to a process only after you confirm it.
- It writes its settings and one history file, `~/Library/Application Support/Tare/History.tare`, which holds totals for the whole Mac and no names of apps.
