"""Records every line Biscuit says, with Math Garden's Kokoro voice (Isabella), into
assets/voice/<key>.ogg. Run it after adding a week (tools/make_week.py runs it for you):

    ~/math-garden/build/voice-env/bin/python tools/make_voice.py

Lines come from data/lines.json and every weeks/*/week.json (each word, its sentence,
and its helpers). Only missing clips are recorded; clips no longer used
are removed. The key is the same hash the game uses (Game.voice_key).
"""
import glob, hashlib, json, os, re, subprocess, sys, tempfile
import numpy as np, soundfile as sf
from kokoro_onnx import Kokoro

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
KOKORO = os.path.expanduser("~/math-garden/build/kokoro")
VOICE = "bf_isabella"
OUT = os.path.join(ROOT, "assets/voice")
SPEED = 0.92


def key(text):
    t = re.sub(" +", " ", text.strip().lower())
    return hashlib.md5(t.encode()).hexdigest()[:16]


def all_lines():
    lines = json.load(open(os.path.join(ROOT, "data/lines.json")))
    weeks = [json.load(open(p)) for p in sorted(glob.glob(os.path.join(ROOT, "weeks/*/week.json")))]
    # What Biscuit says when Penny taps things along the road.
    for p in sorted(glob.glob(os.path.join(ROOT, "assets/scenes/*/scene.json"))):
        for prop in json.load(open(p)).get("props", []):
            if prop.get("say"):
                lines.setdefault("_scene_" + prop["say"], prop["say"])
    out = []
    for v in lines.values():
        for text in (v if isinstance(v, list) else [v]):
            if "{dest}" in text:
                out += [text.replace("{dest}", w.get("destination", "the end of the road")) for w in weeks]
            else:
                out.append(text)
    for w in weeks:
        for word in w["words"]:
            out += [word["word"], word["sentence"]] + [h["say"] for h in word.get("helpers", [])]
    return out


def trim(audio, sr, pad=0.05, thresh=0.01):
    loud = np.where(np.abs(audio) > thresh)[0]
    if len(loud) == 0:
        return audio
    return audio[max(0, loud[0] - int(sr * pad)):min(len(audio), loud[-1] + int(sr * pad))]


def main():
    os.makedirs(OUT, exist_ok=True)
    wanted = {key(t): t for t in all_lines()}
    todo = [(k, t) for k, t in wanted.items() if not os.path.exists(os.path.join(OUT, k + ".ogg"))]
    print(f"{len(todo)} of {len(wanted)} lines to record")
    if todo:
        kk = Kokoro(os.path.join(KOKORO, "kokoro-v1.0.onnx"), os.path.join(KOKORO, "voices-v1.0.bin"))
        with tempfile.TemporaryDirectory() as tmp:
            for k, text in todo:
                audio, sr = kk.create(text, voice=VOICE, speed=SPEED, lang="en-gb")
                wav = os.path.join(tmp, "line.wav")
                sf.write(wav, trim(audio, sr), sr)
                subprocess.run(["ffmpeg", "-loglevel", "error", "-y", "-i", wav, "-ac", "1", "-ar", "22050",
                                "-c:a", "libvorbis", "-q:a", "4", os.path.join(OUT, k + ".ogg")], check=True)
    for f in os.listdir(OUT):
        if f.endswith(".ogg") and f[:-4] not in wanted:
            os.remove(os.path.join(OUT, f))
            if os.path.exists(os.path.join(OUT, f + ".import")):
                os.remove(os.path.join(OUT, f + ".import"))
    print("done")


if __name__ == "__main__":
    main()
