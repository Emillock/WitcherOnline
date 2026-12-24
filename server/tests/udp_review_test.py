"""Game-free integration test of the compiled Witcher Online UDP server."""
import argparse
import contextlib
import os
import select
import shutil
import socket
import subprocess
import tempfile
import time
from pathlib import Path


def check(condition, message):
    if not condition:
        raise AssertionError(message)


def connect(stack, port):
    client = stack.enter_context(socket.socket(socket.AF_INET, socket.SOCK_DGRAM))
    client.bind(("127.0.0.1", 0))
    client.connect(("127.0.0.1", port))
    return client


def round_trip(clients, token, ids, requested=None, payload="x"):
    """All players must receive the current state of every active player."""
    names = {sock: name for name, sock in clients.items()}
    pending = {name: set(clients) for name in clients}
    requested = requested or {}
    deadline = time.monotonic() + 5
    next_send = 0
    while any(pending.values()):
        now = time.monotonic()
        check(now < deadline, f"round {token}: missing states {pending}")
        if now >= next_send:
            for name, sock in clients.items():
                fields = ["COOP"]
                if name in requested:
                    fields.append(str(requested[name]))
                fields.extend([name, "en", token, payload])
                sock.send("\t".join(fields).encode())
            next_send = now + 0.15
        ready, _, _ = select.select(list(names), [], [], 0.05)
        for sock in ready:
            fields = sock.recv(65536).decode().split("\t")
            if len(fields) != 6 or fields[0] != "COOP" or fields[3:5] != ["en", token]:
                continue
            sender = fields[2]
            check(sender in clients, f"unexpected sender {sender}")
            check(fields[5] == payload, f"corrupted state from {sender}")
            player_id = int(fields[1])
            check(player_id > 0, "invalid player ID")
            check(ids.setdefault(sender, player_id) == player_id,
                  f"player ID changed for {sender}")
            pending[names[sock]].discard(sender)
    check(len(set(ids.values())) == len(ids), f"duplicate player IDs: {ids}")


def answers(sock, seconds, opcode, name, token, until=None):
    """Sends a state every 0.1 s for `seconds`; returns what came back as (opcode, sender, token) triples."""
    got = []
    end = time.monotonic() + seconds
    while time.monotonic() < end:
        sock.send(f"{opcode}\t{name}\ten\t{token}".encode())
        ready, _, _ = select.select([sock], [], [], 0.1)
        while ready:
            fields = sock.recv(65536).decode().split("\t")
            got.append(tuple((fields[0], *(fields[2:3] or fields[1:2]), fields[-1])))
            ready, _, _ = select.select([sock], [], [], 0)
        if until and until(got):
            break
    return got


def same_name(stack, port):
    """Everyone behind a relay has its address, so only a port that fell silent may be taken for one that moved."""
    first, second = connect(stack, port), connect(stack, port)
    answers(first, 0.5, "COOP", "Twin", "first")
    refused = []
    deadline = time.monotonic() + 8
    while time.monotonic() < deadline and not refused:
        heard = answers(first, 0.2, "COOP", "Twin", "first")
        check(("COOP", "Twin", "second") not in heard, "two players with one name were merged")
        refused = [a for a in answers(second, 0.2, "COOP", "Twin", "second") if a[0] == "ERROR"]
    check(refused and refused[0][2] == "USERNAME_TAKEN", "the second Twin was not told its name is taken")
    print("PASS: a second player with a name in use is told so, and the first one plays on", flush=True)

    # the first one's port changes (a router does this): it is the same player once the old port is silent
    moved = connect(stack, port)
    started = time.monotonic()
    got = answers(moved, 6, "COOP", "Twin", "moved", lambda g: ("COOP", "Twin", "moved") in g)
    check(("COOP", "Twin", "moved") in got, "a player whose port changed was not let back in")
    check(not [a for a in got if a[0] == "ERROR"], "a player whose port changed was refused")
    print(f"PASS: a changed port was taken over after {time.monotonic() - started:.1f} s", flush=True)


def largest_id(stack, port):
    """A client may ask for any id. After the largest one a newcomer still gets theirs at once."""
    odd, newcomer = connect(stack, port), connect(stack, port)
    odd.send(b"COOP\t2147483647\tOdd\ten\todd")
    time.sleep(0.2)
    started = time.monotonic()
    got = answers(newcomer, 10, "COOP", "Newcomer", "new", lambda g: ("COOP", "Newcomer", "new") in g)
    took = time.monotonic() - started
    check(("COOP", "Newcomer", "new") in got and took < 1, f"a newcomer waited {took:.1f} s after a packet with the largest id")
    print(f"PASS: a newcomer after the largest id was let in in {took:.2f} s", flush=True)


def console(server, log):
    """A command given twice must not end the console: `list` still answers after it."""
    def say(line):
        server.stdin.write(line + b"\n")
        server.stdin.flush()
    for _ in range(2):
        say(b"whitelist 192.0.2.1")
    time.sleep(0.3)
    before = log.read_text(errors="replace").count("---- Connected players")
    say(b"list")
    deadline = time.monotonic() + 3
    while log.read_text(errors="replace").count("---- Connected players") == before:
        check(time.monotonic() < deadline, "the console is dead after whitelisting an address twice")
        time.sleep(0.05)
    check("'192.0.2.1' is already in whitelist" in log.read_text(errors="replace"), "no answer to the second whitelist")
    print("PASS: the console answers after the same address is whitelisted twice", flush=True)


def stop_tree(server):
    """`java` can be a launcher with the real one as its child, which kill() would leave running."""
    if os.name == "nt":
        subprocess.run(["taskkill", "/T", "/F", "/PID", str(server.pid)], capture_output=True)
    else:
        server.kill()


def main():
    parser = argparse.ArgumentParser()
    parser.add_argument("classes", type=Path, help="directory with the compiled Java classes")
    args = parser.parse_args()
    with tempfile.TemporaryDirectory(prefix="wo-udp-review-") as tmp, contextlib.ExitStack() as stack:
        root = Path(tmp)
        classes = root / "classes"
        shutil.copytree(args.classes.resolve(), classes)
        with socket.socket(socket.AF_INET, socket.SOCK_DGRAM) as reservation:
            reservation.bind(("127.0.0.1", 0))
            port = reservation.getsockname()[1]
        log = root / "server.log"
        with log.open("wb") as output:
            server = subprocess.Popen(["java", "-cp", str(classes), "WitcherServer", str(port)],
                                      cwd=root, stdin=subprocess.PIPE, stdout=output,
                                      stderr=subprocess.STDOUT)
        try:
            deadline = time.monotonic() + 10
            while f"Starting Witcher Online server on *:{port}" not in log.read_text(errors="replace"):
                check(server.poll() is None, "server exited during startup")
                check(time.monotonic() < deadline, "server startup timed out")
                time.sleep(0.05)
            clients = {name: connect(stack, port) for name in ("Host", "Guest1", "Guest2")}
            ids = {}
            for i in range(20):
                round_trip(clients, f"initial-{i}", ids)
            print(f"PASS: 20 all-to-all updates per player, IDs {ids}", flush=True)
            round_trip(clients, "large", ids, payload="x" * 20000)
            print("PASS: 20 KB snapshots from all three players", flush=True)

            # Stop sending from Guest1 but keep the other two active until the real timeout.
            departed = clients.pop("Guest1")
            deadline = time.monotonic() + 12
            i = 0
            while "Timed out player Guest1;" not in log.read_text(errors="replace"):
                check(time.monotonic() < deadline, "Guest1 did not time out")
                round_trip(clients, f"survivors-{i}", ids)
                i += 1
                time.sleep(0.25)
            print(f"PASS: inactivity expired Guest1; {i} survivor rounds completed", flush=True)
            # Bind the replacement while the old socket is still open to guarantee a new port.
            replacement = connect(stack, port)
            check(replacement.getsockname() != departed.getsockname(), "endpoint did not change")
            departed.close()
            clients["Guest1"] = replacement
            for i in range(20):
                round_trip(clients, f"rejoined-{i}", ids, {"Guest1": ids["Guest1"]})
            check("Restored reserved username Guest1" in log.read_text(errors="replace"),
                  "rejoin did not restore the reserved username")
            print("PASS: new UDP endpoint, original player ID, all three players active", flush=True)
            same_name(stack, port)
            largest_id(stack, port)
            console(server, log)
        finally:
            if server.poll() is None:
                try:
                    server.stdin.write(b"stop\n")
                    server.stdin.flush()
                    server.wait(timeout=5)
                except (OSError, subprocess.TimeoutExpired):
                    stop_tree(server)
                    server.wait(timeout=5)
            server.stdin.close()
            print(log.read_text(errors="replace"))


if __name__ == "__main__":
    main()
