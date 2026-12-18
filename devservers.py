"""Lists running dev servers (node, python, bun, deno, ruby processes listening on a TCP port) as JSON for DevServers.app."""
import json
import os
import re
import subprocess

DEV = re.compile(r"^(node|python|bun|deno|ruby)", re.I)
WRAPPER = re.compile(r"^(node|python|bun|deno|ruby|uv)$", re.I)
TOOLS = ["next", "vite", "uvicorn", "astro", "nuxt", "remix", "wrangler", "http.server", "flask", "django"]

def run(*cmd):
    return subprocess.run(cmd, capture_output=True, text=True).stdout


procs = {}  # pid -> (ppid, rss_kb, cpu, comm, args)
for line in run("ps", "-axo", "pid=,ppid=,rss=,%cpu=,comm=").splitlines():
    pid, ppid, rss, cpu, comm = line.split(None, 4)
    procs[int(pid)] = [int(ppid), int(rss), float(cpu), os.path.basename(comm)]
for line in run("ps", "-axo", "pid=,args=").splitlines():
    pid, _, args = line.strip().partition(" ")
    if int(pid) in procs:
        procs[int(pid)].append(args)

ports = {}  # pid -> {port}
pid = cmd = None
for line in run("lsof", "-nP", "-iTCP", "-sTCP:LISTEN", "-Fpcn").splitlines():
    tag, val = line[0], line[1:]
    if tag == "p":
        pid = int(val)
    elif tag == "c":
        cmd = val
    elif tag == "n" and DEV.match(cmd):
        ports.setdefault(pid, set()).add(int(val.rsplit(":", 1)[1]))

UNITS = {"B": 1 / 1024 ** 2, "K": 1 / 1024, "M": 1, "G": 1024}
mem = {}  # pid -> MB, memory footprint as shown by Activity Monitor (ps RSS ignores compressed memory)
for line in run("top", "-l", "1", "-stats", "pid,mem").splitlines():
    m = re.match(r"^(\d+)\s+([\d.]+)([BKMG])", line)
    if m:
        mem[int(m[1])] = float(m[2]) * UNITS[m[3]]

children = {}
for p, info in procs.items():
    children.setdefault(info[0], []).append(p)


def tree(p):
    out = [p]
    for c in children.get(p, []):
        out += tree(c)
    return out


servers = []
for pid, pset in ports.items():
    if pid not in procs:
        continue  # exited between lsof and ps
    ppid = procs[pid][0]
    if ppid in ports and ports[ppid] & pset:
        continue  # reloader worker (uvicorn --reload): already counted through its parent
    group = tree(pid)
    if ppid > 1 and ppid in procs and WRAPPER.match(procs[ppid][3]):
        group.append(ppid)  # the launcher (next dev, uv run) goes down with its server
    args = " ".join(procs[p][4] if len(procs[p]) > 4 else "" for p in group)
    tool = next((t for t in TOOLS if t in args), procs[pid][3])
    cwd = run("lsof", "-a", "-p", str(pid), "-d", "cwd", "-Fn").split("\nn")[-1].strip()
    servers.append({
        "name": os.path.basename(cwd) or "?",
        "tool": tool,
        "port": min(pset),
        "ram": sum(mem.get(p, procs[p][1] / 1024) for p in group),
        "cpu": sum(procs[p][2] for p in group),
        "rss": sum(procs[p][1] for p in group) / 1024,  # MB actually resident in physical RAM
        "pids": group,
    })

print(json.dumps(sorted(servers, key=lambda s: s["port"])))
