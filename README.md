# Biscuit's Road Trip

A spelling game for Penny (3rd grade). Biscuit, the cat girl from Math Garden, drives a
little red car. When the gas runs low she pulls into a pump, and each pump is one of this
week's spelling words. Spell it and the tank fills up. Spell them all to reach the week's
destination. Made in Godot 4.7 for an iPad in landscape, like Math Garden.

## How a week plays
1. **Warm-up test** (first, every new week): Biscuit says each word and a sentence, and
   Penny spells it on a plain A-Z keyboard with no hints. This shows HOW she misspells
   each word (surprise = "suprise": she can't hear the first r). At the end, "Send to Dad"
   shares her results (Messages, Mail, AirDrop) and copies them too.
2. **Helpers**: you run the weekly script's second step on her results, and every word she
   missed gets 3 helpers aimed at the exact letters she got wrong, each with a picture:
   - a catchphrase: "Surprise! There's an R there!"
   - a silly saying in the word's own letters: "SUR-prise" (never adds or changes a letter)
   - a hidden word: "gingerb-READ"
3. **Driving**: each gas pump is a word. The first time, she picks her favorite helper.
   Then she sees the word with the letters she missed in orange, hears it and her helper,
   and builds it from letter tiles (the word's letters plus decoys, including the wrong
   letter she used). The first time, only the right next letter goes in, so she never
   practices a wrong spelling. Words she got right in the warm-up go straight to "from memory".
4. Misses come back a few pumps later. **Practice test** any time after the warm-up.

Easy-to-read choices: a cream page, dark gray letters, extra space between letters,
one warm color for the letters to focus on, no timers, errorless first practice.

## A new week of words
Step 1, the list (then publish, and she does the warm-up):
```bash
cd ~/spelling-road
build/py-env/bin/python tools/make_week.py new burn turn church purple nurse Thursday --theme "the UR sound"
```
Step 2, helpers from what she sent you (paste it, then Ctrl-D), then publish again:
```bash
build/py-env/bin/python tools/make_week.py helpers
```
You can also type "word = how she spelled it" lines from a paper test. A review page shows
each word, what she wrote, why it went wrong, and the helpers with pictures. To change
anything, edit `weeks/<id>/week.json` or swap a picture, then run
`~/math-garden/build/voice-env/bin/python tools/make_voice.py`.

Keys: `ANTHROPIC_API_KEY` (or `ant auth login`) and `PIXELLAB_API_KEY`, set in the
environment or in `~/spelling-road/.env` (not committed).

## Files
- `weeks/<id>/week.json` + pictures, `weeks/index.json` (newest first)
- `scripts/road.gd`: the drive, gas gauge, pumps and trip end
- `scripts/pump.gd`: one word (pick a helper, learn, spell with tiles, type for tests, oops)
- `scripts/word_view.gd`: how a word is drawn (spacing, tricky letters)
- `scripts/game.gd`: week loading, save, voice. `data/lines.json`: Biscuit's lines
- `tools/make_week.py`, `tools/make_voice.py`, `tools/review_week.py`, `tools/publish_web.sh`

## Self-test
Plays through a pump and a trip and saves screenshots to `build/shots/`:
```bash
/Applications/Godot.app/Contents/MacOS/Godot --path ~/spelling-road -- --shots
```
