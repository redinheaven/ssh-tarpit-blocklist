# SSH Tarpit Blocklist

A public IP blocklist of observed automated SSH brute-force and scanning activity, **continuously updated automatically every day**.

The data comes from an [endlessh SSH tarpit](https://github.com/skeeto/endlessh), which holds incoming SSH connections, and [Fail2ban](https://github.com/fail2ban/fail2ban), which detects and bans repeated SSH authentication failures. The combined list is deduplicated; an address can appear in both source counts.

## Current statistics

<!-- STATS_START -->
| Metric | Value |
| --- | ---: |
| Total unique IPs | 11,154 |
| endlessh IPs | 8,711 |
| Fail2ban IPs | 2,492 |
| Total attempts (endlessh) | 45,508 |
| Total trapped hours (endlessh) | 1,437.9 |
| Updated at | 2026-12-07 05:10:04 +08:00 |
<!-- STATS_END -->

Statistics are read from [`stats.json`](stats.json). Attempts and trapped hours are endlessh measurements; Fail2ban attempt totals are not included in the supplied data.

## Download

[`blocklist.txt`](blocklist.txt) is a plain-text file with one IP address per line and no header. The current list contains IPv4 addresses.

```text
https://raw.githubusercontent.com/redinheaven/ssh-tarpit-blocklist/main/blocklist.txt
```

```bash
curl -fsSL --retry 3 \
  https://raw.githubusercontent.com/redinheaven/ssh-tarpit-blocklist/main/blocklist.txt \
  -o blocklist.txt
```

## Usage examples

Review the list and your trusted-address exceptions before applying it. These examples require Linux, administrator privileges, and the relevant firewall or Fail2ban tools.

### ipset and iptables

This Bash example downloads the list, builds a replacement IPv4 set, and swaps it into use after loading succeeds. It blocks listed addresses from accessing TCP port 22; adjust the port to your SSH configuration. Run it again to refresh the set, including removing entries absent from the latest list.

```bash
sudo bash <<'SH'
set -eu
list=$(mktemp)
trap 'rm -f "$list"' EXIT
curl -fsSL --retry 3 \
  https://raw.githubusercontent.com/redinheaven/ssh-tarpit-blocklist/main/blocklist.txt \
  -o "$list"
test -s "$list"

ipset create ssh-tarpit hash:ip family inet maxelem 1048576 -exist
ipset create ssh-tarpit-next hash:ip family inet maxelem 1048576 -exist
ipset flush ssh-tarpit-next
while IFS= read -r ip || [ -n "$ip" ]; do
  [ -z "$ip" ] || ipset add ssh-tarpit-next "$ip" -exist
done < "$list"
ipset swap ssh-tarpit-next ssh-tarpit
ipset destroy ssh-tarpit-next

iptables -C INPUT -p tcp --dport 22 -m set --match-set ssh-tarpit src -j DROP 2>/dev/null ||
  iptables -I INPUT -p tcp --dport 22 -m set --match-set ssh-tarpit src -j DROP
SH
```

The set and firewall rule need your usual firewall persistence mechanism to survive a reboot. See the [ipset manual](https://ipset.netfilter.org/ipset.man.html) for set administration.

### Fail2ban

Import the list into an existing, enabled SSH jail. Replace `sshd` if your jail uses another name. Imported bans follow that jail's actions and ban duration; this example adds bans and does not synchronize removals.

```bash
sudo bash <<'SH'
set -eu
list=$(mktemp)
trap 'rm -f "$list"' EXIT
curl -fsSL --retry 3 \
  https://raw.githubusercontent.com/redinheaven/ssh-tarpit-blocklist/main/blocklist.txt \
  -o "$list"
test -s "$list"
while IFS= read -r ip || [ -n "$ip" ]; do
  [ -z "$ip" ] || fail2ban-client set sshd banip "$ip"
done < "$list"
SH
```

See the [Fail2ban client reference](https://github.com/fail2ban/fail2ban/blob/master/man/fail2ban-client.1) for jail and ban commands. Refresh your imports on your own schedule to consume the daily updates.

## False positives and removal requests

An address reflects observed activity, not a permanent judgment about its current owner. Dynamic IPs can be reassigned, and legitimate users may inherit a previously listed address.

If you believe an address is listed incorrectly, [open an Issue requesting removal](https://github.com/redinheaven/ssh-tarpit-blocklist/issues/new) and include the affected IP and a brief explanation. Avoid posting credentials or unrelated personal information.

## Repository automation

After the daily data refresh writes `blocklist.txt` and `stats.json`, run:

```powershell
pwsh -NoProfile -File ./scripts/sync_and_push.ps1
```

Windows PowerShell 5.1 can also run the script using `powershell` in place of `pwsh`. The script refreshes only the marked statistics section above. If `blocklist.txt`, `stats.json`, or `README.md` changed, it commits those files with `chore: update blocklist (YYYY-MM-DD)` and pushes to `origin main`. Git authentication and an existing checkout on `main` are required. Invoke it from your daily automation after updating the data.

## 中文摘要

本项目收集 endlessh SSH 蜜罐与 Fail2ban 观察到的自动化 SSH 暴力破解、扫描 IP，去重后发布，并且**每天自动持续更新**。最新统计见上表；可通过原始文件链接下载，按需导入 ipset 或 Fail2ban。动态 IP 可能重新分配，如遇误报，请提交 Issue 申请移除。
