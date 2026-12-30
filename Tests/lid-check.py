"""Bounded observer. Does not send input, start Awake, or create sleep assertions."""
import datetime
import json
import subprocess
import time

start = time.time()
last = start
closed = None
largest = 0
samples = 0
while time.time() - start < 240:
    result = subprocess.run(["/usr/local/bin/awake","status"], capture_output=True, text=True,timeout=6)
    data = json.loads(result.stdout)
    now = time.time()
    largest = max(now-last,largest)
    last = now
    print(datetime.datetime.now().isoformat(timespec="milliseconds"),json.dumps(data),flush=True)
    if data.get("lidClosed"):
        if closed is None:
            closed = now
        samples += 1
    elif closed is not None and samples > 1 and data.get("lidClosed") is False:
        print(f"{samples} closed samples, elapsed {now-closed:.1f}s, longest gap {largest:.2f}s",flush=True)
        break
    time.sleep(1)
