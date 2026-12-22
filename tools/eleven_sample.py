"""Try ElevenLabs voices for Biscuit: one short clip per voice, plus the current Kokoro voice
for comparison, in build/voice_samples/.

    python3 tools/eleven_sample.py --list          # voices on the account
    python3 tools/eleven_sample.py                 # clips from the default picks
    python3 tools/eleven_sample.py VOICE_ID ...    # clips from these voices

Needs ELEVENLABS_API_KEY (environment or ~/spelling-road/.env, which git ignores).
Each clip costs about 250 characters of the free tier's monthly allowance.
"""
import json
import os
import subprocess
import sys
import urllib.request

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
OUT = os.path.join(ROOT, "build", "voice_samples")
MODEL = os.environ.get("ELEVEN_MODEL", "eleven_multilingual_v2")
# Warm, young-sounding premade voices to try first (used if the account has them).
PICKS = ["Lily", "Jessica", "Matilda", "Sarah", "Laura", "Alice"]
LINES = [
    "Hi, I'm Biscuit! Let's go on a road trip!",
    "Low on gas! Let's stop for ice cream. Every letter is a scoop!",
    "We built a snowman with a carrot nose.",
    "Wow, perfect! Super speller!",
]


def key():
    k = os.environ.get("ELEVENLABS_API_KEY", "")
    env = os.path.join(ROOT, ".env")
    if not k and os.path.exists(env):
        for line in open(env):
            if line.startswith("ELEVENLABS_API_KEY="):
                k = line.split("=", 1)[1].strip().strip('"')
    if not k:
        sys.exit("No ELEVENLABS_API_KEY in the environment or .env")
    return k


def api(path, body=None):
    req = urllib.request.Request("https://api.elevenlabs.io" + path, method="POST" if body else "GET",
                                 data=json.dumps(body).encode() if body else None,
                                 headers={"xi-api-key": key(), "Content-Type": "application/json"})
    with urllib.request.urlopen(req, timeout=90) as r:
        return r.read()


def voices():
    return json.loads(api("/v1/voices"))["voices"]


def main():
    os.makedirs(OUT, exist_ok=True)
    vs = voices()
    if "--list" in sys.argv:
        for v in vs:
            labels = v.get("labels", {})
            print(v["voice_id"], v["name"], labels.get("gender", ""), labels.get("age", ""), labels.get("accent", ""))
        return
    ids = [a for a in sys.argv[1:] if not a.startswith("-")]
    if ids:
        chosen = [v for v in vs if v["voice_id"] in ids]
    else:
        chosen = [v for name in PICKS for v in vs if v["name"].split(" ")[0] == name][:4]
    text = "\n\n".join(LINES)
    for v in chosen:
        audio = api(f"/v1/text-to-speech/{v['voice_id']}?output_format=mp3_44100_128",
                    {"text": text, "model_id": MODEL,
                     "voice_settings": {"stability": 0.45, "similarity_boost": 0.8, "style": 0.35}})
        name = v["name"].split(" ")[0].lower()
        open(os.path.join(OUT, f"eleven_{name}.mp3"), "wb").write(audio)
        print("wrote", f"eleven_{name}.mp3")
    # The current voice saying the same lines, for comparison.
    sys.path.insert(0, os.path.join(ROOT, "tools"))
    import make_voice
    files = [os.path.join(ROOT, "assets", "voice", make_voice.key(t) + ".ogg") for t in LINES]
    files = [f for f in files if os.path.exists(f)]
    if files:
        args = ["ffmpeg", "-y", "-loglevel", "error"]
        for f in files:
            args += ["-i", f]
        args += ["-filter_complex", "".join(f"[{i}:a]apad=pad_dur=0.6[a{i}];" for i in range(len(files)))
                 + "".join(f"[a{i}]" for i in range(len(files))) + f"concat=n={len(files)}:v=0:a=1",
                 os.path.join(OUT, "current_kokoro.mp3")]
        subprocess.run(args, check=True)
        print("wrote current_kokoro.mp3")


if __name__ == "__main__":
    main()
