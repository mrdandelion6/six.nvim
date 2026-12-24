#!/usr/bin/env python3
"""Live mic dictation helper for six.nvim (<leader>cd).

Streams 16 kHz mono s16 PCM from PipeWire (pw-record), emits dB level updates
and transcripts (via `whisperctl`) as JSON lines on stdout, and reads `stop` /
`cancel` / `pause` / `resume` commands from stdin. The mic is closed while paused.

Audio is kept in one growing window that is transcribed again as you talk
(`partial`), so whisper sees the whole sentence, pauses included. The window is
closed (`commit`) at a long pause, or a shorter one once it's long enough.
"""

from __future__ import annotations

import array
import collections
import fcntl
import json
import math
import os
import queue
import shutil
import signal
import subprocess
import sys
import tempfile
import threading
import time
import wave
from pathlib import Path
from typing import TextIO

SAMPLE_RATE = 16000
FRAME_MS = 25
FRAME_SAMPLES = SAMPLE_RATE * FRAME_MS // 1000
FRAME_BYTES = FRAME_SAMPLES * 2

# 2-stage 1st-order high-pass filter (~300 Hz at 16 kHz) rejects DC & 60 Hz hum
_HP_ALPHA = 0.8946

MIN_RMS = 0.002
SPEECH_RATIO = 2.0
END_SILENCE_FRAMES = 80  # ~2s pause always commits the window
SOFT_SILENCE_FRAMES = 24  # ~0.6s pause commits it once it's SOFT_WINDOW_FRAMES long
SOFT_WINDOW_FRAMES = 480  # ~12s
MAX_WINDOW_FRAMES = 1000  # ~25s, whisper's own window is 30s
CUT_SEARCH_FRAMES = 320  # at the max, cut at the quietest spot in the last ~8s
CUT_SPAN_FRAMES = 8  # ~0.2s, how long that spot is
PARTIAL_INTERVAL_FRAMES = 10  # ~0.25s of new audio between live updates
PRE_ROLL_FRAMES = 32  # ~0.8s kept before speech onset
SILENT_DB = -48.0

_out_lock = threading.Lock()


def emit(payload: dict[str, object]) -> None:
    line = json.dumps(payload, ensure_ascii=False)
    with _out_lock:
        try:
            sys.stdout.write(line + "\n")
            sys.stdout.flush()
        except BrokenPipeError:
            pass


def find_whisperctl() -> str | None:
    found = shutil.which("whisperctl")
    if found:
        return found
    fallback = Path.home() / ".local" / "bin" / "whisperctl"
    return str(fallback) if fallback.is_file() and os.access(fallback, os.X_OK) else None


def hold_wake_listener() -> TextIO | None:
    """Take whisper-agent's listen.lock so its wake-word listener lets go of the
    mic and doesn't queue the same speech in whisperd. Freed when we exit."""
    path = Path(os.environ.get("XDG_RUNTIME_DIR", "/tmp")) / "whisper-agent" / "listen.lock"
    if not path.is_file():
        return None
    lock = open(path, "a", encoding="utf-8")
    # the listener itself takes the lock for an instant on every frame
    for _ in range(20):
        try:
            fcntl.flock(lock, fcntl.LOCK_EX | fcntl.LOCK_NB)
            return lock
        except BlockingIOError:
            time.sleep(0.005)
    lock.close()
    return None


def quietest_cut(levels: list[float]) -> int:
    """Frame index in the middle of the quietest spot near the end."""
    first = max(1, len(levels) - CUT_SEARCH_FRAMES)
    starts = range(first, len(levels) - CUT_SPAN_FRAMES + 1)
    best = min(starts, key=lambda i: sum(levels[i : i + CUT_SPAN_FRAMES]))
    return best + CUT_SPAN_FRAMES // 2


def speech_band_rms(pcm_bytes: bytes) -> float:
    samples = array.array("h")
    samples.frombytes(pcm_bytes)
    n = len(samples)
    if n == 0:
        return 0.0
    a = _HP_ALPHA
    prev_x1 = 0.0
    prev_y1 = 0.0
    prev_x2 = 0.0
    prev_y2 = 0.0
    acc = 0.0
    inv = 1.0 / 32768.0
    for s in samples:
        x1 = s * inv
        y1 = a * (prev_y1 + x1 - prev_x1)
        prev_x1, prev_y1 = x1, y1
        y2 = a * (prev_y2 + y1 - prev_x2)
        prev_x2, prev_y2 = y1, y2
        acc += y2 * y2
    return math.sqrt(acc / n)


def transcribe_frames(whisperctl: str, frames: list[bytes], fast: bool) -> str | None:
    """The text, or None if whisperd failed."""
    if not frames:
        return ""
    runtime_dir = Path(os.environ.get("XDG_RUNTIME_DIR", "/tmp"))
    runtime_dir.mkdir(parents=True, exist_ok=True)
    with tempfile.NamedTemporaryFile(dir=runtime_dir, prefix="nvim_dict_", suffix=".wav", delete=False) as tf:
        wav_path = Path(tf.name)
    try:
        with wave.open(str(wav_path), "wb") as wf:
            wf.setnchannels(1)
            wf.setsampwidth(2)
            wf.setframerate(SAMPLE_RATE)
            wf.writeframes(b"".join(frames))
        res = subprocess.run(
            [whisperctl, "transcribe-fast" if fast else "transcribe", str(wav_path)],
            stdout=subprocess.PIPE,
            stderr=subprocess.PIPE,
            text=True,
            check=False,
        )
        if res.returncode != 0:
            err = res.stderr.strip()
            if err:
                emit({"type": "error", "message": err})
            return None
        return res.stdout.strip()
    finally:
        wav_path.unlink(missing_ok=True)


def start_recording(pw_record: str) -> subprocess.Popen[bytes]:
    return subprocess.Popen(
        [pw_record, "--raw", "--latency=30ms", "--rate=16000", "--channels=1", "--format=s16", "-"],
        stdout=subprocess.PIPE,
        stderr=subprocess.DEVNULL,
    )


def end_recording(proc: subprocess.Popen[bytes]) -> None:
    if proc.poll() is None:
        proc.terminate()
        try:
            proc.wait(timeout=1.0)
        except subprocess.TimeoutExpired:
            proc.kill()
    if proc.stdout is not None:
        proc.stdout.close()


def main() -> int:
    pw_record = shutil.which("pw-record")
    if not pw_record:
        emit({"type": "error", "message": "pw-record not found on PATH"})
        return 1
    whisperctl = find_whisperctl()
    if not whisperctl:
        emit({"type": "error", "message": "whisperctl not found"})
        return 1

    stop_mode: dict[str, str | None] = {"mode": None}
    proc_holder: dict[str, subprocess.Popen[bytes] | None] = {"proc": None}
    paused = threading.Event()

    def trigger_stop(mode: str) -> None:
        if stop_mode["mode"] is None or mode == "cancel":
            stop_mode["mode"] = mode
        p = proc_holder["proc"]
        if p is not None and p.poll() is None:
            try:
                p.terminate()
            except OSError:
                pass

    signal.signal(signal.SIGTERM, lambda *_: trigger_stop("stop"))
    signal.signal(signal.SIGINT, lambda *_: trigger_stop("stop"))

    def stdin_watcher() -> None:
        try:
            for line in sys.stdin:
                cmd = line.strip().lower()
                if cmd == "cancel":
                    trigger_stop("cancel")
                    return
                if cmd == "stop":
                    trigger_stop("stop")
                    return
                if cmd == "pause":
                    paused.set()
                elif cmd == "resume":
                    paused.clear()
        except OSError:
            pass
        trigger_stop("stop")

    threading.Thread(target=stdin_watcher, daemon=True).start()

    work_q: queue.Queue[tuple[str, list[bytes]] | None] = queue.Queue()
    worker_busy = threading.Event()

    def worker() -> None:
        last_partial = ""
        partials_ok = True
        while True:
            item = work_q.get()
            if item is None:
                return
            kind, frames = item
            if stop_mode["mode"] == "cancel":
                continue
            if kind == "partial" and not partials_ok:
                continue
            worker_busy.set()
            try:
                text = transcribe_frames(whisperctl, frames, kind == "partial")
            finally:
                worker_busy.clear()
            if stop_mode["mode"] == "cancel":
                continue
            if kind == "commit":
                # whisperd failed: keep what's on screen instead of blanking it
                emit({"type": "commit", "text": last_partial if text is None else text})
                last_partial = ""
            elif text is None:
                partials_ok = False  # ex. a whisperd without transcribe-fast
            elif text:
                last_partial = text
                emit({"type": "partial", "text": text})

    worker_thread = threading.Thread(target=worker, daemon=True)
    worker_thread.start()

    wake_lock = hold_wake_listener()

    proc = start_recording(pw_record)
    proc_holder["proc"] = proc
    assert proc.stdout is not None

    pre_roll: collections.deque[tuple[bytes, float]] = collections.deque(maxlen=PRE_ROLL_FRAMES)
    window: list[bytes] = []
    levels: list[float] = []  # rms of each frame in window
    silent_frames = 0
    frames_since_partial = 0
    heard_since_partial = False
    noise_floor = MIN_RMS * 0.5

    try:
        while stop_mode["mode"] is None:
            if paused.is_set():
                # settle what was said so far, and close the mic until resumed
                if window:
                    work_q.put(("commit", window))
                    window = []
                    levels = []
                pre_roll.clear()
                end_recording(proc)
                while paused.is_set() and stop_mode["mode"] is None:
                    time.sleep(0.03)
                if stop_mode["mode"] is not None:
                    break
                proc = start_recording(pw_record)
                proc_holder["proc"] = proc
                assert proc.stdout is not None

            chunk = proc.stdout.read(FRAME_BYTES)
            if len(chunk) < FRAME_BYTES:
                break

            rms = speech_band_rms(chunk)
            db = 20.0 * math.log10(max(rms, 1e-6))
            thresh = max(MIN_RMS, noise_floor * SPEECH_RATIO)
            is_speech = rms >= thresh
            is_silent = (not is_speech) and (db < SILENT_DB)

            emit({"type": "level", "db": round(db, 1), "silent": is_silent})

            if not is_speech:
                noise_floor = 0.96 * noise_floor + 0.04 * rms

            if not window:
                pre_roll.append((chunk, rms))
                if is_speech:
                    window = [c for c, _ in pre_roll]
                    levels = [r for _, r in pre_roll]
                    pre_roll.clear()
                    silent_frames = 0
                    frames_since_partial = 0
                    heard_since_partial = True
                continue

            window.append(chunk)
            levels.append(rms)
            frames_since_partial += 1
            if is_speech:
                silent_frames = 0
                heard_since_partial = True
            else:
                silent_frames += 1

            if silent_frames >= END_SILENCE_FRAMES or (
                silent_frames >= SOFT_SILENCE_FRAMES and len(window) >= SOFT_WINDOW_FRAMES
            ):
                work_q.put(("commit", window))
                # the end of the pause leads into whatever is said next
                keep = min(PRE_ROLL_FRAMES, silent_frames // 2)
                pre_roll.extend(zip(window[-keep:], levels[-keep:]))
                window = []
                levels = []
            elif len(window) >= MAX_WINDOW_FRAMES:
                cut = quietest_cut(levels)
                work_q.put(("commit", window[:cut]))
                window = window[cut:]
                levels = levels[cut:]
                frames_since_partial = 0
            elif (
                heard_since_partial
                and frames_since_partial >= PARTIAL_INTERVAL_FRAMES
                and not worker_busy.is_set()
                and work_q.empty()
            ):
                frames_since_partial = 0
                heard_since_partial = False
                work_q.put(("partial", list(window)))
    finally:
        end_recording(proc)
        if wake_lock is not None:
            wake_lock.close()

    if stop_mode["mode"] != "cancel":
        if window:
            work_q.put(("commit", window))
        work_q.put(None)
        worker_thread.join(timeout=15.0)
        emit({"type": "done"})

    return 0


if __name__ == "__main__":
    raise SystemExit(main())
