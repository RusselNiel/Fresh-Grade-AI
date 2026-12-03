"""Start Fresh Grade AI FastAPI and mDNS advertisement together.

Run from any directory with the backend virtual environment:
    ./venv/Scripts/python.exe start_backend.py
"""
from __future__ import annotations

import os
import signal
import subprocess
import sys
import time
from pathlib import Path

BACKEND_DIR = Path(__file__).resolve().parent
ADVERTISER = BACKEND_DIR / 'advertise_backend.py'


def main() -> int:
    if not ADVERTISER.is_file():
        print(f'ERROR: Missing {ADVERTISER}')
        print('Place advertise_backend.py beside start_backend.py.')
        return 1

    commands = [
        ('FastAPI', [sys.executable, '-m', 'uvicorn', 'app.main:app', '--host', '0.0.0.0', '--port', '8000']),
        ('mDNS discovery', [sys.executable, str(ADVERTISER)]),
    ]
    processes: list[tuple[str, subprocess.Popen]] = []
    try:
        for name, command in commands:
            process = subprocess.Popen(command, cwd=str(BACKEND_DIR))
            processes.append((name, process))
            print(f'Started {name} (PID {process.pid})', flush=True)
        print('Fresh Grade AI services started. Press Ctrl+C to stop both.', flush=True)
        while True:
            for name, process in processes:
                status = process.poll()
                if status is not None:
                    print(f'{name} exited with status {status}; stopping remaining services.', flush=True)
                    return status if status != 0 else 1
            time.sleep(0.5)
    except KeyboardInterrupt:
        print('\nStopping Fresh Grade AI services...', flush=True)
        return 0
    finally:
        for _, process in processes:
            if process.poll() is None:
                process.terminate()
        for _, process in processes:
            try:
                process.wait(timeout=5)
            except subprocess.TimeoutExpired:
                process.kill()
                process.wait()
        print('All services stopped.', flush=True)


if __name__ == '__main__':
    raise SystemExit(main())
