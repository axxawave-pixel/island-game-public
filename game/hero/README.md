# Hero look (job/hero-look)
The hero's body, face, hair and clothes, all made in code. Nothing is copied from any other game.

- `hero_look.gd` (HeroLook): a look is a dictionary of text ids (`body, hair, hair_color, beard, skin, eye_shape, eye_color, mouth, brow, mark, ears, outfit`). `HeroLook.random(rng)`, `HeroLook.fix(look)` (junk and unknown ids become the default), `HeroLook.entry/ids/color`.
- `data/looks.json`: every choice (2 bodies, 12 hair, 6 beards, 16 hair colours, 12 skins, 10 eye shapes, 14 eye colours, 10 mouths, 8 brows, 8 marks, 4 ears, 6 outfits) and the default look.
- `hero_mesh.gd` (HeroMesh): mesh builder (lofts, tubes, balls, grids), one ArrayMesh per part.
- `hero_parts.gd` (HeroParts): every part, cached by key. Switching looks while playing costs about 0.2 ms when the parts were built before.
- `face.gdshader`: the face is drawn from the position on the head (eyes, iris, highlights, lashes, brows, mouth, marks), so it stays crisp. Uniforms `blink`, `hurt`, `effort`.
- `cloth.gdshader`, `hair.gdshader`: worn cloth/leather/metal, and two-tone hair.
- `HeroBody.set_look(look)` rebuilds the meshes; the pivot skeleton does not change, so `data/hero_moves.json` still works. `HeroBody._process` does the random blink (every 2 to 6 s), the hurt face (HURT/DOWN), the effort face (SWING/DODGE) and the white flash.

Try it: `pwsh -NoProfile -File tools/run_hidden.ps1 -Script res://tools/look_shots.gd -Size 1920x1080 -Timeout 300000` (pictures in build/shots). Test: `godot --headless --path . -s res://tests/hero_look_test.gd`.

Guessed / missing: hair is chunky tubes, not carved; no hats; no walk-cycle cloth physics; eyes cannot look around yet (uniform `look` exists); skin tones are tuned by eye in warm light only; no menu to pick a look yet.
