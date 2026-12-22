"""Records every line Biscuit says, with the ElevenLabs voice Ruby Roo (Australian), into
assets/voice/<key>.ogg. Run it after adding a week (tools/make_week.py runs it for you):

    ~/math-garden/build/voice-env/bin/python tools/make_voice.py

Lines come from data/lines.json and every weeks/*/week.json (each word, its sentence,
and its helpers). Only missing clips are recorded; clips no longer used
are removed. The key is the same hash the game uses (Game.voice_key).
data/say_as.json gives a spoken spelling for lines the voice reads wrongly (clip names
still come from the line itself); use --redo after changing one.

Needs ELEVENLABS_API_KEY (environment or .env, which git ignores). Costs about half a credit
per character. Changing VOICE or MODEL re-records everything; new clips wait in
build/voice_new/ and only replace the old ones once every line is recorded, so a run that
stops part way never mixes voices and can simply be run again.

    --redo KEY ...    record these clips again (first letters of the key are enough)
    --stage           record, but leave the clips in build/voice_new/
"""
import glob, hashlib, json, os, re, subprocess, sys, tempfile, time
import urllib.error, urllib.request
from concurrent.futures import ThreadPoolExecutor
import numpy as np, soundfile as sf

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
VOICE = "b8gbDO0ybjX1VA89pBdX"  # Ruby Roo
MODEL = "eleven_multilingual_v2"
OUT = os.path.join(ROOT, "assets/voice")
NEW = os.path.join(ROOT, "build/voice_new")
MARKER = os.path.join(OUT, "VOICE.txt")
SPEED = 0.92  # a touch slower than normal, for a young listener
RATE = 24000
LOUDNESS = 0.18  # every clip is brought to this level, so none is quieter than the rest
AT_ONCE = 3  # the plan's limit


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


def api_key():
    k = os.environ.get("ELEVENLABS_API_KEY", "")
    env = os.path.join(ROOT, ".env")
    if not k and os.path.exists(env):
        for line in open(env):
            if line.startswith("ELEVENLABS_API_KEY="):
                k = line.split("=", 1)[1].strip().strip("\"'")
    if not k:
        sys.exit("No ELEVENLABS_API_KEY in the environment or .env")
    return k


def say_as():
    return json.load(open(os.path.join(ROOT, "data/say_as.json")))


def level(audio):
    """Even out loudness, without clipping."""
    loud = audio[np.abs(audio) > 0.02]
    if len(loud) == 0:
        return audio
    gain = LOUDNESS / np.sqrt(np.mean(loud ** 2))
    return audio * min(gain, 0.97 / np.max(np.abs(audio)))


def speak(text, api, seed):
    """Returns (audio, credits)."""
    body = json.dumps({"text": text, "model_id": MODEL, "seed": seed,
                       "voice_settings": {"speed": SPEED}}).encode()
    url = f"https://api.elevenlabs.io/v1/text-to-speech/{VOICE}?output_format=pcm_{RATE}"
    for attempt in range(5):
        req = urllib.request.Request(url, data=body, headers={"xi-api-key": api, "Content-Type": "application/json"})
        try:
            with urllib.request.urlopen(req, timeout=60) as r:
                pcm = np.frombuffer(r.read(), dtype="<i2").astype(np.float32) / 32768
                return pcm, int(r.headers.get("character-cost", 0))
        except urllib.error.HTTPError as e:
            if e.code not in (429, 500, 502, 503) or attempt == 4:
                raise SystemExit(f"ElevenLabs refused ({e.code}): {e.read()[:300]!r}")
            time.sleep(2 ** attempt)


def main():
    args = sys.argv[1:]
    redo = [a for a in args if not a.startswith("-")]
    os.makedirs(OUT, exist_ok=True)
    os.makedirs(NEW, exist_ok=True)
    wanted = {key(t): t for t in all_lines()}
    voice = f"{VOICE} {MODEL} {SPEED}"
    changed = not os.path.exists(MARKER) or open(MARKER).read().strip() != voice
    staged = os.path.join(NEW, "VOICE.txt")
    if not os.path.exists(staged) or open(staged).read().strip() != voice:
        for f in glob.glob(os.path.join(NEW, "*.ogg")):
            os.remove(f)
        open(staged, "w").write(voice + "\n")

    def needed(k):
        if any(k.startswith(r) for r in redo):
            return True
        return not os.path.exists(os.path.join(NEW, k + ".ogg")) and (
            changed or not os.path.exists(os.path.join(OUT, k + ".ogg")))

    todo = [(k, t) for k, t in wanted.items() if needed(k)]
    print(f"{len(todo)} of {len(wanted)} lines to record")
    if todo:
        api = api_key()
        spoken = say_as()
        with tempfile.TemporaryDirectory() as tmp:
            def record(item):
                k, text = item
                seed = int(time.time()) % 100000 if redo else int(k[:6], 16)
                audio, cost = speak(spoken.get(text, text), api, seed)
                wav = os.path.join(tmp, k + ".wav")
                sf.write(wav, level(trim(audio, RATE)), RATE)
                part = os.path.join(tmp, k + ".ogg")
                subprocess.run(["ffmpeg", "-loglevel", "error", "-y", "-i", wav, "-ac", "1", "-ar", "22050",
                                "-c:a", "libvorbis", "-q:a", "4", part], check=True)
                os.replace(part, os.path.join(NEW, k + ".ogg"))
                return cost
            with ThreadPoolExecutor(AT_ONCE) as pool:
                print(f"used {sum(pool.map(record, todo))} credits")
    if "--stage" in args:
        print("left in build/voice_new/")
        return
    for f in glob.glob(os.path.join(NEW, "*.ogg")):
        if os.path.basename(f)[:-4] in wanted:
            os.replace(f, os.path.join(OUT, os.path.basename(f)))
        else:
            os.remove(f)
    open(MARKER, "w").write(voice + "\n")
    for f in os.listdir(OUT):
        if f.endswith(".ogg") and f[:-4] not in wanted:
            os.remove(os.path.join(OUT, f))
            if os.path.exists(os.path.join(OUT, f + ".import")):
                os.remove(os.path.join(OUT, f + ".import"))
    print("done")


if __name__ == "__main__":
    main()
