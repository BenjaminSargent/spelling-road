"""Makes a new week of spelling words for Biscuit's Road Trip.

    cd ~/spelling-road
    build/py-env/bin/python tools/make_week.py burn turn church purple nurse Thursday
    build/py-env/bin/python tools/make_week.py --file words.txt --theme "the UR sound"

What it does:
  1. Asks Claude for each word's tricky letters, 3 silly ways to say it (with a picture idea
     for each), a sentence, look-alike decoy letters and sometimes a memory trick. Claude
     also picks a destination and scenery for the week's road trip.
  2. Draws every silly picture (and new scenery if needed) with PixelLab.
  3. Saves weeks/<id>/week.json, adds the week to weeks/index.json (newest first).
  4. Records Biscuit's voice for the new lines (tools/make_voice.py) and imports into Godot.
Then look it over (tools/review_week.py makes a contact sheet), and publish.

Keys: ANTHROPIC_API_KEY (or `ant auth login`) and PIXELLAB_API_KEY, from the environment
or from a .env file in this folder (never committed).
"""
import argparse, base64, concurrent.futures as cf, datetime, json, os, re, subprocess, sys, urllib.request

import anthropic
from pydantic import BaseModel

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
GODOT = "/Applications/Godot.app/Contents/MacOS/Godot"
VOICE_PY = os.path.expanduser("~/math-garden/build/voice-env/bin/python")
PIXELLAB = "https://api.pixellab.ai/v2/create-image-pixflux"
STYLE = ", cute cartoon, children's book style, bright cheerful colors, simple background"


class Silly(BaseModel):
    show: str      # how it's written on screen, exaggerated part in CAPS, e.g. "fry-END"
    say: str       # what Biscuit's voice reads, e.g. "Fry. End."
    picture: str   # a picture of the silly version, for PixelLab


class Word(BaseModel):
    word: str
    marked: str    # the word with tricky letters in [brackets], e.g. "fr[ie]nd"
    sentence: str
    decoys: list[str]
    mnemonic: str  # "" when there's no good memory trick
    silly: list[Silly]


class Week(BaseModel):
    title: str
    destination: str
    scene: str             # one word: snow, beach, farm, city, forest, desert, space ...
    backdrop_picture: str  # the wide scenery the road runs through
    goal_picture: str      # the place she arrives at
    words: list[Word]


PROMPT = """You help make a spelling game for Penny, a 3rd grader who finds some spellings tricky.
Each week she gets a spelling list. Her family helps her remember tricky spellings by
making up silly ways to SAY each word that exaggerate the tricky part, so the spelling
is in the sound: Wednesday -> "WED-NES-day", friend -> "fry-END", knife -> "kuh-NIFE".
In the game, Biscuit (a cat girl) drives a car; each gas pump is one word.

For every word give:
- marked: the word with its tricky letters in [square brackets] (silent letters, odd vowel
  teams, double letters, letters that make an unexpected sound). Removing the brackets
  must give the word exactly. Usually 1-3 tricky spots.
- silly: exactly 3 silly ways to say it. Each one must keep every letter of the real
  spelling audible or visible, with the tricky part exaggerated. Prefer ones that sound
  like real things a kid can picture (fry + END, PEA-OH-pull, cow-OLD), or that hide a
  real word inside (gingerbread has READ; ornament has NAME). Write "show" with the
  exaggerated part in CAPITALS and hyphens between parts. Write "say" for a text-to-speech
  voice, as short words or sounds separated by full stops ("Fry. End."). Write "picture"
  as one sentence describing a funny, kind, kid-friendly cartoon of that silly version (no
  words or letters in the picture, no scary or gross things).
- sentence: one short sentence a 3rd grader would hear on a spelling test.
- decoys: exactly 3 single look-alike or sound-alike letters she might wrongly use
  (e.g. b/d, c/k/s, ee/ea). Lowercase.
- mnemonic: a short memory trick only when there's a really good one (like "sleigh has
  eigh, like eight!"), otherwise "".
Also pick a fun destination for the road trip that fits the list (or the theme), a
one-word scene, and picture descriptions for the scenery and the destination
("backdrop_picture": a wide side-view landscape with a road along the bottom edge;
"goal_picture": the destination building or place on its own).

Here are two words from an earlier week, as examples of the style:
{examples}
"""


def env(name):
    if os.environ.get(name):
        return os.environ[name]
    path = os.path.join(ROOT, ".env")
    if os.path.exists(path):
        for line in open(path):
            k, _, v = line.strip().partition("=")
            if k == name:
                return v.strip().strip('"')
    return None


def examples():
    path = os.path.join(ROOT, "weeks/2026-12-holiday/week.json")
    if not os.path.exists(path):
        return ""
    words = json.load(open(path))["words"]
    pick = [w for w in words if w["word"] in ("sleigh", "gingerbread")]
    for w in pick:
        w.setdefault("mnemonic", "")
    return json.dumps(pick, indent=1)


def ask_claude(words, theme):
    if env("ANTHROPIC_API_KEY"):
        os.environ["ANTHROPIC_API_KEY"] = env("ANTHROPIC_API_KEY")
    client = anthropic.Anthropic()
    request = f"This week's words: {', '.join(words)}."
    if theme:
        request += f" This week's theme: {theme}."
    response = client.beta.messages.parse(
        model="claude-opus-5-5",
        max_tokens=16000,
        # If a safety check ever declines, the API retries on a fallback model itself.
        betas=["server-side-fallback-2026-07-01"],
        fallbacks="default",
        thinking={"type": "adaptive"},
        output_config={"effort": "high"},
        system=PROMPT.format(examples=examples()),
        messages=[{"role": "user", "content": request}],
        output_format=Week,
    )
    if response.stop_reason == "refusal" or response.parsed_output is None:
        sys.exit(f"Claude didn't return a week (stop reason: {response.stop_reason}).")
    return response.parsed_output


def check(week, words):
    """Fixes small slips so the game never shows a wrong spelling."""
    out = []
    for w in week.words:
        if re.sub(r"[\[\]]", "", w.marked) != w.word:
            print(f"  note: {w.word}: tricky-letter marks didn't match, showing it unmarked")
            w.marked = w.word
        w.decoys = [d.strip()[:1] for d in w.decoys if d.strip()][:3]
        w.silly = w.silly[:3]
        if len(w.silly) < 3:
            print(f"  note: {w.word}: only {len(w.silly)} silly versions")
        out.append(w)
    missing = set(words) - {w.word for w in out}
    if missing:
        print("  note: no entry for", ", ".join(sorted(missing)))
    return out


def draw(description, path, width, height, transparent):
    body = json.dumps({
        "description": description,
        "image_size": {"width": width, "height": height},
        "no_background": transparent,
        "outline": "single color black outline",
        "detail": "medium detail",
    }).encode()
    req = urllib.request.Request(PIXELLAB, body, {
        "Authorization": "Bearer " + env("PIXELLAB_API_KEY"), "Content-Type": "application/json"})
    for attempt in range(3):
        try:
            with urllib.request.urlopen(req, timeout=180) as r:
                data = json.load(r)
            open(path, "wb").write(base64.b64decode(data["image"]["base64"]))
            return path
        except Exception as e:  # network hiccup or busy: try again
            err = e
    raise RuntimeError(f"PixelLab failed for {os.path.basename(path)}: {err}")


def main():
    ap = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    ap.add_argument("words", nargs="*")
    ap.add_argument("--file", help="a text file with one word per line")
    ap.add_argument("--theme", default="", help='e.g. "the UR sound" or "holiday words"')
    ap.add_argument("--id", help="week id (default: date + title)")
    args = ap.parse_args()
    words = list(args.words)
    if args.file:
        words += [l.strip() for l in open(args.file) if l.strip()]
    words = [w for w in dict.fromkeys(words)]
    if not words:
        ap.error("give the words, or --file")
    for key in ("PIXELLAB_API_KEY",):
        if not env(key):
            sys.exit(f"{key} isn't set (environment or {ROOT}/.env)")

    print(f"Asking Claude about {len(words)} words...")
    week = ask_claude(words, args.theme)
    week.words = check(week, words)
    slug = re.sub(r"[^a-z0-9]+", "-", week.title.lower()).strip("-")
    week_id = args.id or f"{datetime.date.today():%Y-%m-%d}-{slug}"
    folder = os.path.join(ROOT, "weeks", week_id)
    os.makedirs(folder, exist_ok=True)

    jobs = []
    for w in week.words:
        for i, s in enumerate(w.silly):
            jobs.append((s.picture + STYLE, os.path.join(folder, f"{w.word.lower()}_{i}.png"), 160, 160, False))
    scene = re.sub(r"[^a-z]", "", week.scene.lower()) or "snow"
    art = os.path.join(ROOT, "assets/art")
    if not os.path.exists(os.path.join(art, f"backdrop_{scene}.png")):
        jobs.append((week.backdrop_picture + ", wide side-scrolling landscape, cozy and cheerful, children's book style",
                     os.path.join(art, f"backdrop_{scene}.png"), 400, 224, False))
    if not os.path.exists(os.path.join(art, f"goal_{scene}.png")):
        jobs.append((week.goal_picture + ", children's book style", os.path.join(art, f"goal_{scene}.png"), 160, 160, True))
    print(f"Drawing {len(jobs)} pictures with PixelLab...")
    with cf.ThreadPoolExecutor(4) as pool:
        for done in pool.map(lambda j: draw(*j), jobs):
            print("  drew", os.path.relpath(done, ROOT))

    out = week.model_dump()
    out["id"] = week_id
    out["scene"] = scene
    json.dump(out, open(os.path.join(folder, "week.json"), "w"), indent=2)
    index_path = os.path.join(ROOT, "weeks/index.json")
    index = json.load(open(index_path)) if os.path.exists(index_path) else {"weeks": []}
    index["weeks"] = [{"id": week_id, "title": week.title}] + [w for w in index["weeks"] if w["id"] != week_id]
    json.dump(index, open(index_path, "w"), indent=1)

    print("Recording Biscuit's voice...")
    subprocess.run([VOICE_PY, os.path.join(ROOT, "tools/make_voice.py")], check=True)
    print("Importing into Godot...")
    subprocess.run([GODOT, "--headless", "--path", ROOT, "--import"], check=True,
                   stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)
    subprocess.run([sys.executable, os.path.join(ROOT, "tools/review_week.py"), week_id], check=False)
    print(f"\nDone: weeks/{week_id}  \"{week.title}\" -> {week.destination}")
    for w in week.words:
        print(f"  {w.word:14} {w.marked:16} " + " | ".join(s.show for s in w.silly))
    print("\nLook it over, then publish with:  tools/publish_web.sh")


if __name__ == "__main__":
    main()
