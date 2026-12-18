#!/usr/bin/env python3
"""Live mic dictation helper for six.nvim (<leader>cd).

Streams 16 kHz mono s16 PCM from PipeWire (pw-record), emits dB level updates
and phrase-by-phrase transcripts (via `whisperctl transcribe`) as JSON lines on
stdout, and reads `stop` / `cancel` commands from stdin.
"""

from __future__ import annotations

import array
import collections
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
import wave
from pathlib import Path

SAMPLE_RATE = 16000
FRAME_MS = 25
FRAME_SAMPLES = SAMPLE_RATE * FRAME_MS // 1000
FRAME_BYTES = FRAME_SAMPLES * 2

# 2-stage 1st-order high-pass filter (~300 Hz at 16 kHz) rejects DC & 60 Hz hum
_HP_ALPHA = 0.8946

MIN_RMS = 0.003
SPEECH_RATIO = 3.0
SILENCE_FRAMES = 24  # ~0.60s pause commits the current phrase
PARTIAL_INTERVAL_FRAMES = 30  # ~0.75s between live partial updates while talking
MAX_CHUNK_FRAMES = 480  # ~12s max before committing a long continuous phrase
PRE_ROLL_FRAMES = 12  # ~0.30s kept before speech onset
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


def transcribe_frames(whisperctl: str, frames: list[bytes]) -> str:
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
            [whisperctl, "transcribe", str(wav_path)],
            stdout=subprocess.PIPE,
            stderr=subprocess.PIPE,
            text=True,
            check=False,
        )
        if res.returncode != 0:
            err = res.stderr.strip()
            if err:
                emit({"type": "error", "message": err})
            return ""
        return res.stdout.strip()
    finally:
        wav_path.unlink(missing_ok=True)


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
        except OSError:
            pass
        trigger_stop("stop")

    threading.Thread(target=stdin_watcher, daemon=True).start()

    work_q: queue.Queue[tuple[str, list[bytes]] | None] = queue.Queue()
    worker_busy = threading.Event()

    def worker() -> None:
        while True:
            item = work_q.get()
            if item is None:
                return
            kind, frames = item
            if stop_mode["mode"] == "cancel":
                continue
            worker_busy.set()
            try:
                text = transcribe_frames(whisperctl, frames)
            finally:
                worker_busy.clear()
            if stop_mode["mode"] == "cancel":
                continue
            if kind == "commit":
                emit({"type": "commit", "text": text})
            elif text:
                emit({"type": "partial", "text": text})

    worker_thread = threading.Thread(target=worker, daemon=True)
    worker_thread.start()

    proc = subprocess.Popen(
        [pw_record, "--raw", "--latency=30ms", "--rate=16000", "--channels=1", "--format=s16", "-"],
        stdout=subprocess.PIPE,
        stderr=subprocess.DEVNULL,
    )
    proc_holder["proc"] = proc
    assert proc.stdout is not None

    pre_roll: collections.deque[bytes] = collections.deque(maxlen=PRE_ROLL_FRAMES)
    utt_frames: list[bytes] = []
    speech_started = False
    silent_frames = 0
    frames_since_partial = 0
    noise_floor = MIN_RMS * 0.5
    smooth_db = -60.0

    try:
        while stop_mode["mode"] is None:
            chunk = proc.stdout.read(FRAME_BYTES)
            if len(chunk) < FRAME_BYTES:
                break

            rms = speech_band_rms(chunk)
            db = 20.0 * math.log10(max(rms, 1e-6))
            thresh = max(MIN_RMS, noise_floor * SPEECH_RATIO)
            is_speech = rms >= thresh
            is_silent = (not is_speech) and (db < SILENT_DB)

            emit({"type": "level", "db": round(db, 1), "silent": is_silent})

            if is_speech:
                if not speech_started:
                    speech_started = True
                    utt_frames.extend(pre_roll)
                    frames_since_partial = 0
                utt_frames.append(chunk)
                silent_frames = 0
                frames_since_partial += 1
                if len(utt_frames) >= MAX_CHUNK_FRAMES:
                    work_q.put(("commit", utt_frames))
                    utt_frames = []
                    speech_started = False
                    frames_since_partial = 0
                elif (
                    frames_since_partial >= PARTIAL_INTERVAL_FRAMES
                    and not worker_busy.is_set()
                    and work_q.empty()
                ):
                    frames_since_partial = 0
                    work_q.put(("partial", list(utt_frames)))
            else:
                noise_floor = 0.96 * noise_floor + 0.04 * rms
                if not speech_started:
                    pre_roll.append(chunk)
                else:
                    utt_frames.append(chunk)
                    silent_frames += 1
                    if silent_frames >= SILENCE_FRAMES:
                        work_q.put(("commit", utt_frames))
                        utt_frames = []
                        speech_started = False
                        silent_frames = 0
                        frames_since_partial = 0
    finally:
        if proc.poll() is None:
            proc.terminate()
            try:
                proc.wait(timeout=1.0)
            except subprocess.TimeoutExpired:
                proc.kill()

    if stop_mode["mode"] != "cancel":
        if speech_started and utt_frames:
            work_q.put(("commit", utt_frames))
        work_q.put(None)
        worker_thread.join(timeout=15.0)
        emit({"type": "done"})

    return 0


if __name__ == "__main__":
    raise SystemExit(main())
