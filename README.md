# Biscuit's Road Trip

A spelling game for Penny (3rd grade). Biscuit, the cat girl from Math Garden, drives a
little red car. When the gas runs low she pulls into a pump, and each pump is one of this
week's spelling words. Spell it and the tank fills up. Spell them all to reach the week's
destination. Made in Godot 4.7 for an iPad in landscape, like Math Garden.

## How a word plays
1. **Pick** (first time only): three silly ways to say the word, each with a picture
   (friend = "fry-END", a french fry crossing the finish line). She taps to hear each,
   then picks her favorite.
2. **Learn**: the word is big and widely spaced, with the tricky letters in orange and
   underlined. "Hear it" says the word and a sentence. "Silly!" says her silly version
   while the tricky letters bounce.
3. **Spell**: she builds the word from letter tiles (the word's letters plus 3 look-alike
   decoys). The first time, only the right next letter goes in, so she never practices a
   wrong spelling. A wrong tap wiggles and Biscuit says the silly version again.
4. Once she's spelled a word right, later trips ask for it **from memory**. If it's wrong,
   they look at it together and build it again, and the word comes back a few pumps later.
5. **Practice test** (title screen or trip end): Biscuit says each word and a sentence, and
   she spells it with no help. At the end it shows what she got right and what she wrote.

Easy-to-read choices: a cream page, dark gray letters, extra space between letters,
one warm color for tricky letters, no timers, errorless first practice.

## A new week of words
```bash
cd ~/spelling-road
build/py-env/bin/python tools/make_week.py --theme "the UR sound" burn turn church purple nurse Thursday
```
Claude writes the tricky letters, silly versions, sentences and decoys. PixelLab draws the
pictures (about 3 per word, plus new scenery when the theme needs it). Then Biscuit's voice
records the new lines, and a review page opens. To change anything, edit
`weeks/<id>/week.json` or swap a picture file, then run
`~/math-garden/build/voice-env/bin/python tools/make_voice.py`.

Keys: `ANTHROPIC_API_KEY` (or `ant auth login`) and `PIXELLAB_API_KEY`, set in the
environment or in `~/spelling-road/.env` (not committed).

## Files
- `weeks/<id>/week.json` + pictures, `weeks/index.json` (newest first)
- `scripts/road.gd`: the drive, gas gauge, pumps and trip end
- `scripts/pump.gd`: one word (pick, learn, spell, oops)
- `scripts/word_view.gd`: how a word is drawn (spacing, tricky letters)
- `scripts/game.gd`: week loading, save, voice. `data/lines.json`: Biscuit's lines
- `tools/make_week.py`, `tools/make_voice.py`, `tools/review_week.py`, `tools/publish_web.sh`

## Self-test
Plays through a pump and a trip and saves screenshots to `build/shots/`:
```bash
/Applications/Godot.app/Contents/MacOS/Godot --path ~/spelling-road -- --shots
```
