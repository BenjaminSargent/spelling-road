"""Makes a week of spelling words for Biscuit's Road Trip, in two steps.

Step 1, a new list (Monday):
    cd ~/spelling-road
    build/py-env/bin/python tools/make_week.py new burn turn church purple nurse Thursday --theme "the UR sound"
  Claude writes a sentence and look-alike letters for each word, and picks a destination
  and scenery. No helpers yet. Publish (tools/publish_web.sh); the game opens with a
  warm-up test where Biscuit reads each word and Penny spells it on a plain A-Z keyboard.
  At the end she taps "Send to Dad", which shares lines like "surprise = suprise".

Step 2, helpers aimed at her mistakes:
    build/py-env/bin/python tools/make_week.py helpers
  Paste what she sent (or type your own "word = how she spelled it" lines from a paper
  test), then press Ctrl-D. Or: --results file.txt. For each word she missed, the script
  finds the letters she got wrong, and Claude explains the mistake and writes 3 helpers
  aimed right at that spot, each with a picture:
    catchphrase  "Surprise! There's an R there!"
    silly        say it the way it's spelled, in its own letters: "SUR-prise"
    hidden       a real word hiding in the spelling: "gingerb-READ"
  Silly and hidden helpers must use exactly the word's letters, in order (the script
  checks; any that don't are dropped). PixelLab draws the pictures, the voice records,
  and a review page opens. Then publish again.

Keys: ANTHROPIC_API_KEY (or `ant auth login`) and PIXELLAB_API_KEY, from the environment
or from a .env file in this folder (never committed).
"""
import argparse, base64, concurrent.futures as cf, datetime, json, os, re, subprocess, sys, urllib.request
from typing import Literal

import anthropic
from pydantic import BaseModel

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
GODOT = "/Applications/Godot.app/Contents/MacOS/Godot"
VOICE_PY = os.path.expanduser("~/math-garden/build/voice-env/bin/python")
PIXELLAB = "https://api.pixellab.ai/v2/create-image-pixflux"
STYLE = ", cute cartoon, children's book style, bright cheerful colors, simple background"


# ---------------------------------------------------------------- step 1: the list

class NewWord(BaseModel):
    word: str
    sentence: str        # a short sentence using the word, read in the warm-up and tests
    decoys: list[str]    # 3 single look-alike/sound-alike letters


class NewWeek(BaseModel):
    title: str           # e.g. "The UR Sound"
    destination: str     # where Biscuit drives, e.g. "the Beach"
    scene: str           # one lowercase word for the scenery: snow, beach, farm, city...
    backdrop_picture: str
    goal_picture: str
    words: list[NewWord]


NEW_PROMPT = """You help make a spelling game for Penny, a 3rd grader. Biscuit (a cat girl in a
red convertible) drives somewhere each week, stopping at a gas pump for each spelling word.

For each of this week's words give:
- sentence: a short, warm sentence a 3rd grader would enjoy, using the word once.
- decoys: 3 single lowercase letters a child might wrongly use in this word (sound-alikes
  or look-alikes, like c/k/s, b/d, a/e). They are extra tiles, so any letter is fine.

Also pick a title for the week, a fun destination that fits the theme, a one-word scene
name, a description of a wide side-scrolling backdrop for that scene (no road, no people),
and of the destination building or landmark (one object, no background)."""


# ---------------------------------------------------------------- step 2: helpers

class Helper(BaseModel):
    kind: Literal["catchphrase", "silly", "hidden"]
    show: str      # what's shown (see the rules)
    say: str       # what Biscuit says out loud, spelled for a text-to-speech voice
    picture: str   # one sentence describing a funny, kind cartoon of this helper


class WordHelp(BaseModel):
    word: str
    why: str       # one short sentence for the parent: what kind of mistake this is
    marked: str    # the word with the letters to focus on in [brackets]
    decoys: list[str]
    helpers: list[Helper]


class HelpWeek(BaseModel):
    words: list[WordHelp]


HELP_PROMPT = """You help make a spelling game for Penny, a 3rd grader who finds some
spellings tricky. She just took a warm-up test. For each word she MISSED you get the real
word, what she wrote, and the letters of the real word she got wrong (in [brackets]).

First work out HOW she went wrong: a letter she can't hear (the first r in "surprise"),
a vowel sound spelled another way (holaday for holiday), a soft c written as s, a doubled
or undoubled letter, a silent letter, letters in the wrong order, and so on. Every helper
must be aimed at exactly that spot. Don't try to fix parts of the word she already
spells right, and never show or say her wrong spelling.

For each missed word give:
- why: one short plain sentence for her dad saying what the mistake was.
- marked: the real word with the letters to focus on in [square brackets]. Usually the
  letters she got wrong; you may widen it to the whole spelling pattern (sl[eigh]).
  Removing the brackets must give the exact word.
- decoys: 3 single lowercase letters, including the wrong letter(s) she used, so she
  practises choosing the right one.
- helpers: exactly 3, one of each kind, all aimed at her mistake:
  1. catchphrase: a short, bouncy line that names the tricky letter(s), like
     "Surprise! There's an R there!" or "December starts with a C sound, spelled C!".
     show and say are the same words.
  2. silly: say the word the way it's spelled. show is the word's OWN letters, in order,
     split into chunks with "-", with the chunk holding the tricky letters in CAPITALS
     and the rest lowercase: "SUR-prise", "De-CEM-ber" (keep a capital first letter for
     names like December). Do not add, drop, double or change ANY letter: removing the
     dashes must give the exact word (ignoring capitals). say is how Biscuit says it,
     exaggerating that chunk, written so a text-to-speech voice says it right
     ("SURRR. prize!" or "Dee. SEM. ber"). Use periods between chunks.
  3. hidden: a real word (or name) hiding inside the spelling right at the tricky spot,
     written the same way: "gingerb-READ" (a gingerbread man reading a book),
     "or-NAME-nt". Same letter rule as silly. If no real word hides at that spot, write
     another catchphrase instead (kind "catchphrase").
- picture: for each helper, one sentence describing a funny, kind, kid-friendly cartoon
  that shows the helper's idea (no words or letters in the picture, since a picture
  can't spell reliably).

Example:
{example}"""

EXAMPLE = {
    "word": "surprise", "why": "She left out the first r, which is hard to hear.",
    "marked": "su[r]prise", "decoys": ["s", "e", "z"],
    "helpers": [
        {"kind": "catchphrase", "show": "Surprise! There's an R there!", "say": "Surprise! There's an R there!",
         "picture": "a cheerful pirate popping out of a birthday present, shouting arrr"},
        {"kind": "silly", "show": "SUR-prise", "say": "SURRR. prize!",
         "picture": "a puppy growling grrr at a gift box with a bow"},
        {"kind": "catchphrase", "show": "Two R's, like a car going rrr, rrr!", "say": "Two R's, like a car going rrr, rrr!",
         "picture": "a little red race car zooming past a present with two exhaust puffs"},
    ],
}


# ---------------------------------------------------------------- shared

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


def ask_claude(system, request, schema, effort="high"):
    if env("ANTHROPIC_API_KEY"):
        os.environ["ANTHROPIC_API_KEY"] = env("ANTHROPIC_API_KEY")
    client = anthropic.Anthropic()
    response = client.beta.messages.parse(
        model="claude-opus-5-5",
        max_tokens=16000,
        # If a safety check ever declines, the API retries on a fallback model itself.
        betas=["server-side-fallback-2026-07-01"],
        fallbacks="default",
        thinking={"type": "adaptive"},
        output_config={"effort": effort},
        system=system,
        messages=[{"role": "user", "content": request}],
        output_format=schema,
    )
    if response.stop_reason == "refusal" or response.parsed_output is None:
        sys.exit(f"Claude didn't answer (stop reason: {response.stop_reason}).")
    return response.parsed_output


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
    err = None
    for attempt in range(3):
        try:
            with urllib.request.urlopen(req, timeout=180) as r:
                data = json.load(r)
            open(path, "wb").write(base64.b64decode(data["image"]["base64"]))
            return path
        except Exception as e:  # network hiccup or busy: try again
            err = e
    raise RuntimeError(f"PixelLab failed for {os.path.basename(path)}: {err}")


def draw_all(jobs):
    if not jobs:
        return
    print(f"Drawing {len(jobs)} pictures with PixelLab...")
    with cf.ThreadPoolExecutor(4) as pool:
        for done in pool.map(lambda j: draw(*j), jobs):
            print("  drew", os.path.relpath(done, ROOT))


def finish(week_id):
    print("Recording Biscuit's voice...")
    subprocess.run([VOICE_PY, os.path.join(ROOT, "tools/make_voice.py")], check=True)
    print("Importing into Godot...")
    subprocess.run([GODOT, "--headless", "--path", ROOT, "--import"], check=True,
                   stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)
    subprocess.run([sys.executable, os.path.join(ROOT, "tools/review_week.py"), week_id], check=False)


def need_keys():
    if not env("PIXELLAB_API_KEY"):
        sys.exit(f"PIXELLAB_API_KEY isn't set (environment or {ROOT}/.env)")


def letters(s):
    return "".join(ch for ch in s if ch.isalpha())


def error_mask(word, attempt):
    """Lines up her attempt with the word; True for each letter of the word she missed,
    wrote differently, or added a letter beside. (Same as Game.error_mask in the game.)"""
    a, b = word.lower(), attempt.lower().strip()
    n, m = len(a), len(b)
    d = [[0] * (m + 1) for _ in range(n + 1)]
    for i in range(n + 1):
        d[i][0] = i
    for j in range(m + 1):
        d[0][j] = j
    for i in range(1, n + 1):
        for j in range(1, m + 1):
            d[i][j] = min(d[i - 1][j] + 1, d[i][j - 1] + 1, d[i - 1][j - 1] + (a[i - 1] != b[j - 1]))
    mask = [False] * n
    i, j = n, m
    while i > 0 or j > 0:
        if i > 0 and j > 0 and d[i][j] == d[i - 1][j - 1] + (a[i - 1] != b[j - 1]):
            if a[i - 1] != b[j - 1]:
                mask[i - 1] = True
            i, j = i - 1, j - 1
        elif i > 0 and d[i][j] == d[i - 1][j] + 1:
            mask[i - 1] = True
            i -= 1
        else:
            if i > 0:
                mask[i - 1] = True
            if i < n:
                mask[i] = True
            j -= 1
    return mask


def mark(word, mask):
    out, open_ = "", False
    for ch, on in zip(word, mask):
        if on and not open_:
            out += "["
        elif not on and open_:
            out += "]"
        open_ = on
        out += ch
    return out + ("]" if open_ else "")


def same_letters(word, show):
    return letters(show).lower() == letters(word).lower()


# ---------------------------------------------------------------- commands

def cmd_new(args):
    words = list(args.words)
    if args.file:
        words += [l.strip() for l in open(args.file) if l.strip()]
    words = list(dict.fromkeys(words))
    if not words:
        sys.exit("give the words, or --file")
    need_keys()
    print(f"Asking Claude about {len(words)} words...")
    request = f"This week's words: {', '.join(words)}." + (f" Theme: {args.theme}." if args.theme else "")
    week = ask_claude(NEW_PROMPT, request, NewWeek, effort="medium")
    by_word = {w.word.lower(): w for w in week.words}
    out_words = []
    for word in words:
        w = by_word.get(word.lower())
        out_words.append({
            "word": word,
            "sentence": w.sentence if w else f"Can you spell {word}?",
            "decoys": [d.strip().lower()[:1] for d in (w.decoys if w else []) if d.strip()][:3],
            "helpers": [],
        })
    slug = re.sub(r"[^a-z0-9]+", "-", week.title.lower()).strip("-")
    week_id = args.id or f"{datetime.date.today():%Y-%m-%d}-{slug}"
    folder = os.path.join(ROOT, "weeks", week_id)
    os.makedirs(folder, exist_ok=True)
    scene = re.sub(r"[^a-z]", "", week.scene.lower()) or "snow"

    jobs = []
    art = os.path.join(ROOT, "assets/art")
    if not os.path.exists(os.path.join(art, f"backdrop_{scene}.png")):
        jobs.append((week.backdrop_picture + ", wide side-scrolling landscape, cozy and cheerful, children's book style",
                     os.path.join(art, f"backdrop_{scene}.png"), 400, 224, False))
    if not os.path.exists(os.path.join(art, f"goal_{scene}.png")):
        jobs.append((week.goal_picture + ", children's book style", os.path.join(art, f"goal_{scene}.png"), 160, 160, True))
    draw_all(jobs)

    json.dump({"id": week_id, "title": week.title, "destination": week.destination, "scene": scene,
               "words": out_words}, open(os.path.join(folder, "week.json"), "w"), indent=2)
    index_path = os.path.join(ROOT, "weeks/index.json")
    index = json.load(open(index_path)) if os.path.exists(index_path) else {"weeks": []}
    index["weeks"] = [{"id": week_id, "title": week.title}] + [w for w in index["weeks"] if w["id"] != week_id]
    json.dump(index, open(index_path, "w"), indent=1)
    finish(week_id)
    print(f"\nDone: weeks/{week_id}  \"{week.title}\" -> {week.destination}")
    print("Publish with tools/publish_web.sh. Penny's first game this week is the warm-up test.")
    print("When she sends her results:  build/py-env/bin/python tools/make_week.py helpers")


def read_results(text, words):
    """Lines like "surprise = suprise" (anything else is ignored) -> {word: attempt}."""
    known = {w["word"].lower(): w["word"] for w in words}
    out = {}
    for line in text.splitlines():
        if "=" not in line:
            continue
        left, _, right = line.partition("=")
        word = known.get(left.strip().lower())
        attempt = re.sub(r"\(right\)", "", right).strip()
        if word and attempt:
            out[word] = attempt
    return out


def cmd_helpers(args):
    index = json.load(open(os.path.join(ROOT, "weeks/index.json")))
    week_id = args.week or index["weeks"][0]["id"]
    folder = os.path.join(ROOT, "weeks", week_id)
    path = os.path.join(folder, "week.json")
    week = json.load(open(path))
    if args.results:
        text = open(args.results).read()
    else:
        print(f"Paste the warm-up results for {week_id} (lines like \"surprise = suprise\"), then Ctrl-D:")
        text = sys.stdin.read()
    results = read_results(text, week["words"])
    if not results:
        sys.exit("No \"word = spelling\" lines for this week's words found.")
    missed = {w: a for w, a in results.items() if a.lower() != w.lower()}
    for w in week["words"]:
        if w["word"] in results:
            w["warmup"] = results[w["word"]]
    print(f"{len(results)} results, {len(missed)} missed: " + ", ".join(f"{w} ({a})" for w, a in missed.items()))
    if not missed:
        json.dump(week, open(path, "w"), indent=2)
        print("Nothing to help with. Saved.")
        return
    need_keys()

    request = "Missed words:\n" + "\n".join(
        f"- {w}: she wrote \"{a}\"; letters she got wrong: {mark(w, error_mask(w, a))}" for w, a in missed.items())
    system = HELP_PROMPT.format(example=json.dumps(EXAMPLE, indent=1))
    print(f"Asking Claude about {len(missed)} words...")
    answer = ask_claude(system, request, HelpWeek)
    by_word = {h.word.lower(): h for h in answer.words}

    jobs = []
    for w in week["words"]:
        h = by_word.get(w["word"].lower())
        if w["word"] not in missed or not h:
            continue
        good = []
        for x in h.helpers:
            if x.kind in ("silly", "hidden") and not same_letters(w["word"], x.show):
                print(f"  dropped {w['word']}: \"{x.show}\" (its letters don't match the word)")
                continue
            good.append(x)
        fallback = mark(w["word"], error_mask(w["word"], missed[w["word"]]))
        marked = h.marked if re.sub(r"[\[\]]", "", h.marked) == w["word"] else fallback
        decoys = [d.strip().lower()[:1] for d in h.decoys if d.strip() and d.strip()[:1].isalpha()][:3]
        w.update({"marked": marked, "why": h.why, "decoys": decoys or w.get("decoys", []),
                  "helpers": [x.model_dump() for x in good]})
        for i, x in enumerate(good):
            jobs.append((x.picture + STYLE, os.path.join(folder, f"{w['word'].lower().replace(' ', '_')}_{i}.png"), 160, 160, False))
    draw_all(jobs)
    json.dump(week, open(path, "w"), indent=2)
    finish(week_id)
    print(f"\nDone: helpers for {len(missed)} words in weeks/{week_id}")
    for w in week["words"]:
        if w.get("helpers"):
            print(f"  {w['word']:14} {w['marked']:16} {w['why']}")
            for x in w["helpers"]:
                print(f"      {x['kind']:11} {x['show']}")
    print("\nLook over the review page, then publish with:  tools/publish_web.sh")


def main():
    ap = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    sub = ap.add_subparsers(dest="cmd", required=True)
    a = sub.add_parser("new", help="start a week from a word list")
    a.add_argument("words", nargs="*")
    a.add_argument("--file", help="a text file with one word per line")
    a.add_argument("--theme", default="", help='e.g. "the UR sound" or "holiday words"')
    a.add_argument("--id", help="week id (default: date + title)")
    b = sub.add_parser("helpers", help="make helpers from her warm-up results")
    b.add_argument("--week", help="week id (default: the newest)")
    b.add_argument("--results", help="a text file with her results (default: paste them)")
    args = ap.parse_args()
    {"new": cmd_new, "helpers": cmd_helpers}[args.cmd](args)


if __name__ == "__main__":
    main()
