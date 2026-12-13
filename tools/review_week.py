"""Makes a review page for a week (every word, what she wrote in the warm-up, the letters to
focus on, and the helpers with their pictures) at build/review-<id>.html and opens it.

    python3 tools/review_week.py 2026-12-holiday

To change something, edit weeks/<id>/week.json (then run tools/make_voice.py with ~/math-garden/build/voice-env/bin/python), or replace
a picture file with one you like better.
"""
import html, json, os, re, subprocess, sys

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))


def main():
    index = json.load(open(os.path.join(ROOT, "weeks/index.json")))
    week_id = sys.argv[1] if len(sys.argv) > 1 else index["weeks"][0]["id"]
    folder = os.path.join(ROOT, "weeks", week_id)
    week = json.load(open(os.path.join(folder, "week.json")))
    rows = []
    for w in week["words"]:
        marked = re.sub(r"\[([^\]]*)\]", r'<b>\1</b>', html.escape(w.get("marked", w["word"])))
        cards = "".join(
            f'<figure><img src="file://{folder}/{w["word"].lower()}_{i}.png">'
            f'<figcaption><em>{h["kind"]}</em> {html.escape(h["show"])}<small>says: {html.escape(h["say"])}</small>'
            f'<small>{html.escape(h["picture"])}</small></figcaption></figure>'
            for i, h in enumerate(w.get("helpers", [])))
        warm = w.get("warmup", "")
        if not warm:
            note = "no warm-up yet"
        elif warm.lower() == w["word"].lower():
            note = "right in the warm-up"
        else:
            note = f"she wrote <b>{html.escape(warm)}</b>. {html.escape(w.get('why', ''))}"
        rows.append(f'<section><h2>{marked}</h2><p class="m">{note}</p><p>{html.escape(w["sentence"])}'
                    f' &nbsp; <i>decoys: {" ".join(w.get("decoys", []))}</i></p><div>{cards}</div></section>')
    page = f"""<!doctype html><meta charset="utf-8"><title>{html.escape(week['title'])}</title>
<style>body{{font-family:-apple-system,sans-serif;background:#fff7e6;color:#2b2d42;margin:30px}}
h2{{font-size:40px;letter-spacing:.12em;margin:0}} h2 b{{color:#e8590c;text-decoration:underline}}
section{{background:#fff;border-radius:18px;padding:18px;margin:0 0 18px}} div{{display:flex;gap:14px}}
figure{{margin:0;width:200px}} img{{width:200px;image-rendering:pixelated;border-radius:10px}}
figcaption{{font-weight:600}} small{{display:block;font-weight:400;color:#7a6a58}} .m{{color:#7a6a58}}</style>
<h1>{html.escape(week['title'])} &rarr; {html.escape(week.get('destination', ''))}</h1>{''.join(rows)}"""
    out = os.path.join(ROOT, f"build/review-{week_id}.html")
    os.makedirs(os.path.dirname(out), exist_ok=True)
    open(out, "w").write(page)
    print("review page:", out)
    if sys.platform == "darwin" and "--no-open" not in sys.argv:
        subprocess.run(["open", out])


if __name__ == "__main__":
    main()
